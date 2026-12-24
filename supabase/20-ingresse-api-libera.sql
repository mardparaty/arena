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
