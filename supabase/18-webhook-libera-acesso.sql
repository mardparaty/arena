-- MAR'D PARATY — Venda na Ingresse libera o acesso na hora.
-- A função ingresse-webhook grava cada aviso em webhook_ingresse; este arquivo transforma o aviso em ingresso liberado.
-- Só vale aviso com assinatura conferida. O que não dá para decidir sozinho fica em webhook_ingresse.erro como "REVISAR: ...".
create extension if not exists pg_cron;

create table if not exists public.ingresse_codigos (
  codigo text primary key, pedido text not null, grupo text not null, tipo text not null, email text not null, nome text,
  ativo boolean not null, atualizado timestamptz not null);
create index if not exists ingresse_codigos_pedido on public.ingresse_codigos (pedido);
create table if not exists public.ingresse_liberacoes (
  pedido text not null, email text not null, tipo text not null, qtd int not null, em timestamptz not null default now(),
  primary key (pedido, email, tipo));
alter table public.ingresse_codigos enable row level security;
alter table public.ingresse_liberacoes enable row level security;
drop policy if exists ingresse_codigos_admin on public.ingresse_codigos;
create policy ingresse_codigos_admin on public.ingresse_codigos for select to authenticated using ((select public.is_admin()));
drop policy if exists ingresse_liberacoes_admin on public.ingresse_liberacoes;
create policy ingresse_liberacoes_admin on public.ingresse_liberacoes for select to authenticated using ((select public.is_admin()));

-- mesma classificação de importar_mailing (17-caiaque-por-dia.sql): mude nos dois
create or replace function public.ingresse_tipo(t text, g text) returns text language sql immutable set search_path = public as $$
  select case
    when t || g like '%WAKE%' then 'Wakeboard' || coalesce(' ' || coalesce(substring(t from '(27|28|29|30)/12'), substring(g from '(27|28|29|30)/12')) || '/12', '')
    when t || g like '%CAIAQUE%' or t || g like '%STAND UP%' or t || g like '%PADDLE%' then 'Caiaque e Stand Up' || coalesce(' ' || coalesce(substring(t from '(27|28|29|30)/12'), substring(g from '(27|28|29|30)/12')) || '/12', '')
    when t like '%PASSAPORTE%' then 'Passaporte'
    when t like '%MINI PACOTE%' then 'Mini pacote'
    when t || g like '%ESCUNA%' then 'Escuna'
    when t like '%RETIRADA%' then '_ret'
    when t like '%PACOTE DI%' then '_pac'
    when g ~ '\d\d/12' then '_festa'
    else '_outro' end $$;

-- refaz o que um pedido libera e aplica só a diferença em ingressos
create or replace function public.ingresse_aplicar_pedido(p_pedido text) returns void
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  for r in
    with c as (select email, grupo, public.ingresse_tipo(tipo, grupo) k, substring(grupo from '(\d\d)/12') dia, count(*)::int q
                 from ingresse_codigos where pedido = p_pedido and ativo group by email, grupo, 3, 4),
    ret as (select coalesce(sum(q), 0)::int rq from c where k = '_ret'), pac as (select coalesce(sum(q), 0)::int pq from c where k = '_pac'),
    f as (select email, dia, sum(q)::int fq from c where k = '_festa' and dia is not null group by email, dia),
    novo as (
      -- passaporte e mini pacote podem gerar um código por festa: conta pessoas, não códigos
      select email, k tipo, max(q)::int qtd from (select email, k, grupo, sum(q) q from c where k in ('Passaporte', 'Mini pacote') group by 1, 2, 3) x group by 1, 2
      union all select email, k, sum(q)::int from c where k not like '\_%' and k not in ('Passaporte', 'Mini pacote') group by 1, 2
      union all select email, 'Avulso ' || dia || '/12', greatest(least(fq, rq - coalesce(sum(fq) over (order by dia, email rows between unbounded preceding and 1 preceding), 0)), 0)::int from f, ret
      union all select email, 'Avulso ' || dia || '/12', least(fq, pq) from f, pac),
    n as (select email, tipo, sum(qtd)::int qtd from novo join tipos_ingresso using (tipo) group by 1, 2 having sum(qtd) > 0),
    v as (select email, tipo, qtd from ingresse_liberacoes where pedido = p_pedido)
    select email, tipo, coalesce(n.qtd, 0) nova, coalesce(n.qtd, 0) - coalesce(v.qtd, 0) dif from n full join v using (email, tipo) where coalesce(n.qtd, 0) <> coalesce(v.qtd, 0)
  loop
    if r.dif > 0 then
      insert into habilitados (email, nome) values (r.email, (select nullif(nome, '') from ingresse_codigos where pedido = p_pedido and email = r.email limit 1))
        on conflict (email) do update set ativo = true;
      insert into ingressos (email, tipo, qtd, origem) values (r.email, r.tipo, r.dif, 'mailing')
        on conflict (email, tipo) do update set qtd = ingressos.qtd + excluded.qtd;
    else
      update ingressos set qtd = greatest(0, qtd + r.dif) where email = r.email and tipo = r.tipo;
      delete from ingressos where email = r.email and tipo = r.tipo and qtd = 0 and origem = 'mailing';
    end if;
    if r.nova = 0 then delete from ingresse_liberacoes where pedido = p_pedido and email = r.email and tipo = r.tipo;
    else insert into ingresse_liberacoes (pedido, email, tipo, qtd) values (p_pedido, r.email, r.tipo, r.nova)
      on conflict (pedido, email, tipo) do update set qtd = excluded.qtd, em = now(); end if;
  end loop;
end $$;

create or replace function public.ingresse_processar(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare w record; p jsonb; v_ev text; v_cod text; v_ped text; v_t text; v_g text; q jsonb; v_email text; v_quando timestamptz; v_nota text; v_ativo boolean; c record; v_cort boolean; v_k text; v_antigo boolean;
  -- a planilha importada cobre as compras até aqui; ingresso criado antes disso só entra se a pessoa ainda não estiver na base
  c_base constant timestamptz := '2026-12-22 18:01-03';
begin
  select * into w from webhook_ingresse where id = p_id for update;
  if not found or w.processado then return; end if;
  begin
    v_ev := w.payload->>'event_type'; p := w.payload->'payload';
    v_cod := p->>'id'; v_ped := coalesce(nullif(p->>'order_id', ''), 'codigo ' || v_cod);
    v_quando := coalesce(nullif(p->>'updated_at', ''), nullif(p->>'created_at', ''), w.payload->>'created_at')::timestamptz;
    if w.headers->>'assinatura' is distinct from 'ok' then v_nota := 'IGNORADO: assinatura ' || coalesce(w.headers->>'assinatura', 'ausente');
    elsif v_ev in ('test', 'code_used') then null;
    elsif coalesce(v_cod, '') = '' then v_nota := 'REVISAR: aviso sem código';
    elsif coalesce(p->'event'->>'name', '') !~* 'paraty' then v_nota := 'REVISAR: outro evento: ' || coalesce(p->'event'->>'name', 'sem nome');
    else
      perform pg_advisory_xact_lock(hashtext(v_ped));
      select * into c from ingresse_codigos where codigo = v_cod;
      v_t := upper(coalesce(p->'ticket'->>'name', '')); v_g := upper(coalesce(p->'ticket'->'group'->>'name', ''));
      v_cort := coalesce((p->'attributes'->>'freepass')::boolean, false);
      v_ativo := coalesce(p->>'status', 'active') = 'active' and v_ev not in ('code_cancelled', 'code_refunded');
      if c.codigo is not null and c.atualizado > v_quando then null; -- aviso antigo que chegou depois
      elsif c.codigo is not null and v_ev = 'code_transferred' and v_cort and coalesce(p->'owner'->>'email', '') <> '' then
        update ingresse_codigos set email = lower(trim(p->'owner'->>'email')), nome = trim(coalesce(p->'owner'->>'name', '')), atualizado = v_quando where codigo = v_cod;
        perform ingresse_aplicar_pedido(c.pedido);
      elsif c.codigo is not null and v_ev = 'code_transferred' then
        update ingresse_codigos set atualizado = v_quando where codigo = v_cod; v_nota := 'REVISAR: ingresso transferido; o acesso continua com quem comprou';
      elsif c.codigo is not null then
        update ingresse_codigos set ativo = v_ativo, atualizado = v_quando, tipo = coalesce(nullif(v_t, ''), tipo), grupo = coalesce(nullif(v_g, ''), grupo) where codigo = v_cod;
        perform ingresse_aplicar_pedido(c.pedido);
      elsif v_ativo and (v_ev = 'code_created' or v_cort) then
        -- cortesia: vale para quem recebeu, não para quem enviou
        q := case when v_cort then coalesce(p->'owner', p->'user') when p->'owner'->>'id' = p->>'buyer_id' then p->'owner' when p->'user'->>'id' = p->>'buyer_id' then p->'user' else coalesce(p->'owner', p->'user') end;
        v_email := lower(trim(coalesce(q->>'email', '')));
        v_k := ingresse_tipo(v_t, v_g); v_antigo := coalesce(nullif(p->>'created_at', '')::timestamptz, v_quando) <= c_base;
        if v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then v_nota := case when v_cort then 'AGUARDANDO: cortesia ainda sem e-mail de quem recebe' else 'REVISAR: venda sem e-mail' end;
        elsif v_antigo and exists (select 1 from habilitados h where h.email = v_email and h.criado_em <= c_base + interval '1 minute') then
          if v_cort and not exists (select 1 from ingressos i where i.email = v_email and i.tipo = v_k) and v_k not in ('_festa', '_outro') then v_nota := 'REVISAR: cortesia antiga de quem já tem acesso: ' || v_g || ' / ' || v_t; end if;
        else
          insert into ingresse_codigos values (v_cod, v_ped, v_g, v_t, v_email, trim(coalesce(q->>'name', '')), true, v_quando);
          perform ingresse_aplicar_pedido(v_ped);
          if v_k = '_outro' then v_nota := 'REVISAR: tipo não reconhecido: ' || v_g || ' / ' || v_t; end if;
        end if;
      elsif v_ev in ('code_cancelled', 'code_refunded') then v_nota := 'REVISAR: cancelamento de compra anterior ao webhook: ' || v_g || ' / ' || v_t;
      elsif v_ev = 'code_transferred' then v_nota := 'REVISAR: transferência de compra anterior ao webhook';
      end if; -- code_updated de compra antiga: já está na base, nada a fazer
    end if;
    update webhook_ingresse set processado = true, erro = v_nota where id = p_id;
  exception when others then
    update webhook_ingresse set erro = 'TENTANDO DE NOVO: ' || left(sqlerrm, 200) where id = p_id;
  end;
end $$;

create or replace function public.ingresse_ao_chegar() returns trigger language plpgsql security definer set search_path = public as $$
begin perform ingresse_processar(new.id); return null; end $$;
drop trigger if exists ingresse_ao_chegar on public.webhook_ingresse;
create trigger ingresse_ao_chegar after insert on public.webhook_ingresse for each row execute function public.ingresse_ao_chegar();

-- a cada 1 minuto: tenta de novo o que tiver falhado
create or replace function public.ingresse_pendentes() returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  for r in select id from webhook_ingresse where not coalesce(processado, false) and recebido_em > now() - interval '7 days' order by id limit 200 loop
    perform ingresse_processar(r.id); n := n + 1; end loop;
  return n;
end $$;

revoke all on function public.ingresse_aplicar_pedido(text), public.ingresse_processar(bigint), public.ingresse_ao_chegar(), public.ingresse_pendentes(), public.ingresse_tipo(text, text) from public, anon, authenticated;
select cron.schedule('ingresse-pendentes', '* * * * *', 'select public.ingresse_pendentes()');
