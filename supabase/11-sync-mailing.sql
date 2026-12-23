-- MAR'D PARATY — Atualização automática dos ingressos a partir do Mailing da Ingresse (Google Sheets).
-- Um Apps Script na conta Google lê a aba "Mailing" a cada 30 min e chama importar_mailing(token, linhas).

alter table public.ingressos add column if not exists origem text not null default 'manual';   -- 'mailing' | 'manual'

create table if not exists public.sync_config (id int primary key default 1 check (id = 1), token text not null);
insert into public.sync_config (id, token) values (1, replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')) on conflict (id) do nothing;
alter table public.sync_config enable row level security;

create table if not exists public.sync_log (
  id bigserial primary key, em timestamptz not null default now(), linhas int, incluidos int, alterados int, removidos int, erro text);
alter table public.sync_log enable row level security;
drop policy if exists sync_log_admin on public.sync_log;
create policy sync_log_admin on public.sync_log for select to authenticated using (public.is_admin());

-- p_rows: [{"tx":..,"grupo":..,"tipo":..,"qtd":..,"email":..,"nome":..}, ...]
create or replace function public.importar_mailing(p_token text, p_rows jsonb) returns json
language plpgsql security definer set search_path = public as $$
declare v_ins int := 0; v_upd int := 0; v_del int := 0; v_linhas int; v_novo_total int; v_atual_total int;
begin
  if p_token is distinct from (select token from public.sync_config where id = 1) then
    perform pg_sleep(1); raise exception 'TOKEN_INVALIDO';
  end if;
  v_linhas := jsonb_array_length(coalesce(p_rows, '[]'::jsonb));

  create temp table _m on commit drop as
  select coalesce(x->>'tx', '') tx, upper(coalesce(x->>'grupo', '')) g, upper(coalesce(x->>'tipo', '')) t,
         coalesce(nullif(regexp_replace(coalesce(x->>'qtd', ''), '\D', '', 'g'), ''), '0')::int q,
         lower(trim(coalesce(x->>'email', ''))) email, trim(coalesce(x->>'nome', '')) nome
    from jsonb_array_elements(coalesce(p_rows, '[]'::jsonb)) x;
  delete from _m where email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or q <= 0;

  create temp table _c on commit drop as
  select *, case
      when t || g like '%WAKE%' then 'Wakeboard'
      when t || g like '%CAIAQUE%' or t || g like '%STAND UP%' or t || g like '%PADDLE%' then 'Caiaque e Stand Up'
      when t like '%PASSAPORTE%' then 'Passaporte'
      when t like '%MINI PACOTE%' then 'Mini pacote'
      when t || g like '%ESCUNA%' then 'Escuna'
      when t like '%RETIRADA%' then '_ret'
      when t like '%PACOTE DI%' then '_pac'
      when g ~ '\d\d/12' then '_festa'
      else '_outro' end as k,
    substring(g from '(\d\d)/12') as dia
  from _m;

  create temp table _n (email text, tipo text, qtd int) on commit drop;
  insert into _n select email, k, sum(q) from _c where k not like '\_%' group by email, k;

  -- festa avulsa + retirada de pulseira no mesmo pedido: libera o dia da festa
  insert into _n
  select email, 'Avulso ' || dia || '/12', sum(lib) from (
    select f.tx, f.email, f.dia,
           greatest(0, least(f.fq, r.rq - coalesce(sum(f.fq) over (partition by f.tx order by f.dia rows between unbounded preceding and 1 preceding), 0))) lib
      from (select tx, max(email) email, dia, sum(q) fq from _c where k = '_festa' group by tx, dia) f
      join (select tx, sum(q) rq from _c where k = '_ret' group by tx) r using (tx)
  ) a where lib > 0 group by email, dia;

  -- pacote diário: libera o dia da festa que a pessoa tem no mesmo e-mail
  insert into _n
  select p.email, 'Avulso ' || f.dia || '/12', least(p.pq, f.fq)
    from (select email, sum(q) pq from _c where k = '_pac' group by email) p
    join (select email, dia, sum(q) fq from _c where k = '_festa' group by email, dia) f using (email);

  create temp table _f on commit drop as
  select n.email, n.tipo, sum(n.qtd)::int qtd from _n n
   where exists (select 1 from public.tipos_ingresso ti where ti.tipo = n.tipo)
     and not exists (select 1 from public.ingressos i where i.email = n.email and i.origem = 'manual')
   group by n.email, n.tipo
  having sum(n.qtd) > 0;

  -- trava de segurança: não aplica uma leitura muito menor que a base atual
  select coalesce(sum(qtd), 0) into v_novo_total from _f where tipo in ('Passaporte', 'Mini pacote');
  select coalesce(sum(qtd), 0) into v_atual_total from public.ingressos where origem = 'mailing' and tipo in ('Passaporte', 'Mini pacote');
  if v_novo_total < v_atual_total * 0.8 then
    insert into public.sync_log (linhas, erro) values (v_linhas, format('IMPORT_SUSPEITO: %s ingressos lidos, %s na base', v_novo_total, v_atual_total));
    return json_build_object('ok', false, 'erro', 'IMPORT_SUSPEITO', 'lidos', v_novo_total, 'base', v_atual_total);
  end if;

  insert into public.habilitados (email, nome)
  select distinct on (c.email) c.email, nullif(c.nome, '') from _c c where c.email in (select email from _f)
  on conflict (email) do update set ativo = true;

  select count(*) into v_ins from _f f where not exists (select 1 from public.ingressos i where i.email = f.email and i.tipo = f.tipo);
  select count(*) into v_upd from _f f join public.ingressos i using (email, tipo) where i.qtd <> f.qtd;
  insert into public.ingressos (email, tipo, qtd, origem) select email, tipo, qtd, 'mailing' from _f
  on conflict (email, tipo) do update set qtd = excluded.qtd, origem = 'mailing';

  delete from public.ingressos i where i.origem = 'mailing'
     and not exists (select 1 from _f f where f.email = i.email and f.tipo = i.tipo);
  get diagnostics v_del = row_count;

  insert into public.sync_log (linhas, incluidos, alterados, removidos) values (v_linhas, v_ins, v_upd, v_del);
  delete from public.sync_log where em < now() - interval '30 days';
  return json_build_object('ok', true, 'linhas', v_linhas, 'incluidos', v_ins, 'alterados', v_upd, 'removidos', v_del);
end $$;
revoke all on function public.importar_mailing(text, jsonb) from public;
grant execute on function public.importar_mailing(text, jsonb) to anon, authenticated;

-- o que já veio do mailing passa a ser controlado por ele; contas de teste/manuais ficam como estão
update public.ingressos set origem = 'mailing'
 where email not in ('marketing@suttonsp.com.br', 'comercialscarletbispo@gmail.com', 'teste.claude@exemplo.com');
