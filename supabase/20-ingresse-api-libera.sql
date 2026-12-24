-- MAR'D PARATY — Pedidos da API da Ingresse viram acesso liberado (a cada minuto, logo após a leitura).
-- Mesmas regras de importar_mailing (17-caiaque-por-dia.sql). Compra: vale para quem comprou. Cortesia: vale para quem recebeu.

-- o que cada e-mail deve ter hoje, segundo os pedidos concluídos na Ingresse; "novo" = tem pedido posterior à última planilha
create or replace function public.ingresse_alvo() returns table (email text, tipo text, qtd int, nome text, novo boolean)
language sql stable security definer set search_path = public as $$
  with o as (
    select pedido, dados d, dados->>'payment_status' = 'FREE' cort, lower(trim(coalesce(dados->>'buyer_email', ''))) comprador,
           ingresse_hora_local(dados->>'order_created_at') > timestamp '2026-12-22 18:01' novo
      from ingresse_pedidos where dados->>'order_status' in ('COMPLETED', 'PARTIALLY_CANCELLED')),
  i as (select pedido, cort, comprador, d->>'buyer_name' cnome, novo, x->>'product_type' pt, upper(coalesce(x->>'group_name', '')) g,
               upper(coalesce(x->>'ticket_name', '')) t, upper(coalesce(x->>'bundle_name', '')) b, upper(coalesce(x->>'product_name', '')) p,
               coalesce((x->>'item_quantity')::int, 0) q, x->'holders' h
          from o, jsonb_array_elements(d->'items') x),
  l as (
    select pedido, novo, comprador email, cnome nome, g, case pt when 'bundle' then b when 'product' then p else t end t, q
      from i where not cort and q > 0 and (pt <> 'ticket' or b = '')
    union all -- cortesia avulsa: um por titular
    select pedido, novo, lower(trim(y->>'email')), y->>'name', g, t, 1 from i, jsonb_array_elements(h) y where cort and pt = 'ticket' and b = ''
    union all -- cortesia de combo: um titular por festa, então conta a festa com mais ingressos
    select pedido, novo, email, max(nome), b, b, max(n)::int from (
      select pedido, novo, lower(trim(y->>'email')) email, max(y->>'name') nome, g, b, count(*) n
        from i, jsonb_array_elements(h) y where cort and pt = 'ticket' and b <> '' group by 1, 2, 3, g, b) z group by pedido, novo, email, b
    union all select pedido, novo, comprador, null, g, p, q from i where cort and pt = 'product' and q > 0),
  c as (select pedido, novo, email, nome, ingresse_tipo(t, g) k, substring(g from '(\d\d)/12') dia, q from l),
  f as (select pedido, novo, email, max(nome) nome, dia, sum(q)::int fq from c where k = '_festa' and dia is not null group by 1, 2, 3, 5),
  n as (
    select email, k tipo, q, nome, novo from c where k not like '\_%'
    union all -- festa avulsa + retirada de pulseira no mesmo pedido: libera o dia da festa
    select f.email, 'Avulso ' || f.dia || '/12', greatest(0, least(f.fq, r.rq - coalesce(sum(f.fq) over (partition by f.pedido order by f.dia, f.email rows between unbounded preceding and 1 preceding), 0)))::int, f.nome, f.novo
      from f join (select pedido, sum(q)::int rq from c where k = '_ret' group by 1) r using (pedido)
    union all
    select p.email, 'Avulso ' || f2.dia || '/12', least(p.pq, f2.fq)::int, null, p.novo or f2.novo
      from (select email, sum(q) pq, bool_or(novo) novo from c where k = '_pac' group by 1) p
      join (select email, dia, sum(fq) fq, bool_or(novo) novo from f group by 1, 2) f2 using (email))
  select n.email, n.tipo, sum(n.q)::int, max(nullif(trim(n.nome), '')), bool_or(n.novo) from n join tipos_ingresso ti on ti.tipo = n.tipo
   where n.q > 0 and n.email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' group by 1, 2 $$;
revoke all on function public.ingresse_alvo() from public, anon, authenticated;

-- deixa ingressos igual ao cálculo. Linhas manuais não são tocadas; em caso de queda grande, não aplica.
create or replace function public.ingresse_sincronizar() returns text
language plpgsql security definer set search_path = public as $$
declare v_ins int; v_upd int; v_del int; v_n int; v_base int;
begin
  perform pg_advisory_xact_lock(hashtext('ingresse_sincronizar'));
  create temp table _alvo on commit drop as
    select a.* from ingresse_alvo() a
     where a.novo or not exists (select 1 from ingressos m where m.email = a.email and m.origem = 'manual');
  select coalesce(sum(qtd), 0) into v_n from _alvo;
  select coalesce(sum(qtd), 0), count(*) filter (where not exists (select 1 from _alvo a where a.email = i.email and a.tipo = i.tipo))
    into v_base, v_del from ingressos i where origem = 'mailing';
  if v_n < v_base * 0.9 or v_del > 25 then
    drop table _alvo; return format('NÃO APLICADO, conferir: %s ingressos na Ingresse, %s na base, %s seriam removidos', v_n, v_base, v_del);
  end if;
  insert into habilitados (email, nome)
    select a.email, max(a.nome) from _alvo a where not exists (select 1 from ingressos i where i.email = a.email and i.tipo = a.tipo) group by 1
    on conflict (email) do update set ativo = true;
  with x as (insert into ingressos (email, tipo, qtd, origem) select email, tipo, qtd, 'mailing' from _alvo on conflict (email, tipo) do nothing returning 1)
    select count(*) into v_ins from x;
  update ingressos i set qtd = a.qtd from _alvo a where i.email = a.email and i.tipo = a.tipo and i.origem = 'mailing' and i.qtd <> a.qtd;
  get diagnostics v_upd = row_count;
  delete from ingressos i where origem = 'mailing' and not exists (select 1 from _alvo a where a.email = i.email and a.tipo = i.tipo);
  get diagnostics v_del = row_count;
  if v_ins + v_upd + v_del > 0 then
    insert into sync_log (linhas, incluidos, alterados, removidos) values (v_n, v_ins, v_upd, v_del);
  end if;
  drop table _alvo; return null;
end $$;

create or replace function public.ingresse_api_fim(p_erro text, p_total int) returns void language plpgsql security definer set search_path = public as $$
declare v_erro text;
begin
  if p_erro is not null then update ingresse_api_estado set ultimo_erro = p_erro, erro_em = now() where id = 1; return; end if;
  begin v_erro := ingresse_sincronizar(); exception when others then v_erro := 'liberar acesso: ' || left(sqlerrm, 200); end;
  -- volta 15 minutos: um pedido pode aparecer no relatório com atraso
  update ingresse_api_estado set ultimo_ok = now(), ultimo_erro = v_erro, erro_em = case when v_erro is null then erro_em else now() end, ultimo_total = p_total,
    desde = (select to_char(max(ingresse_hora_local(atualizado_em)) - interval '15 minutes', 'YYYY-MM-DD"T"HH24:MI:SS') from ingresse_pedidos) where id = 1;
end $$;
revoke all on function public.ingresse_sincronizar() from public, anon, authenticated;

-- a API passa a ser a única fonte: o aviso do webhook continua sendo guardado, mas não mexe mais em ingressos (evita contar em dobro)
drop trigger if exists ingresse_ao_chegar on public.webhook_ingresse;
select cron.unschedule(jobname) from cron.job where jobname = 'ingresse-pendentes';
