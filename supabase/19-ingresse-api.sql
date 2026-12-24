-- MAR'D PARATY — Consulta a API da Ingresse a cada minuto (função ingresse-sync).
-- Etapa 1: só lê e guarda os pedidos em ingresse_pedidos. Ainda não libera acesso.
create extension if not exists pg_net;
create extension if not exists pg_cron;

create table if not exists public.ingresse_pedidos (
  pedido text primary key, dados jsonb not null, atualizado_em text, recebido_em timestamptz not null default now());
create table if not exists public.ingresse_api_estado (
  id int primary key default 1 check (id = 1),
  token text not null default replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
  desde text, ultimo_ok timestamptz, ultimo_erro text, erro_em timestamptz, ultimo_total int);
insert into public.ingresse_api_estado (id) values (1) on conflict do nothing;
alter table public.ingresse_pedidos enable row level security;
alter table public.ingresse_api_estado enable row level security;
revoke all on public.ingresse_api_estado, public.ingresse_pedidos from anon, authenticated;
grant select on public.ingresse_pedidos to authenticated;
grant select on public.ingresse_api_estado to service_role;
drop policy if exists ingresse_pedidos_admin on public.ingresse_pedidos;
create policy ingresse_pedidos_admin on public.ingresse_pedidos for select to authenticated using ((select public.is_admin()));

create or replace function public.ingresse_api_receber(p jsonb) returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  insert into ingresse_pedidos (pedido, dados, atualizado_em)
    select distinct on (o->>'order_id') o->>'order_id', o, coalesce(nullif(o->>'order_updated_at', ''), o->>'order_created_at')
      from jsonb_array_elements(p) o where coalesce(o->>'order_id', '') <> ''
      order by 1, coalesce(nullif(o->>'order_updated_at', ''), o->>'order_created_at') desc
    on conflict (pedido) do update set dados = excluded.dados, atualizado_em = excluded.atualizado_em, recebido_em = now()
      where ingresse_pedidos.dados is distinct from excluded.dados;
  get diagnostics n = row_count; return n;
end $$;

-- horário local do evento, como a API pede (sem fuso)
create or replace function public.ingresse_hora_local(t text) returns timestamp language sql stable set search_path = public as $$
  select case when nullif(t, '') is null then null
    when t ~ '(Z|[+-]\d\d(:?\d\d)?)$' and t ~ '\d\d:\d\d' then t::timestamptz at time zone 'America/Sao_Paulo' else t::timestamp end $$;

create or replace function public.ingresse_api_fim(p_erro text, p_total int) returns void language plpgsql security definer set search_path = public as $$
begin
  if p_erro is not null then update ingresse_api_estado set ultimo_erro = p_erro, erro_em = now() where id = 1; return; end if;
  -- volta 15 minutos: um pedido pode aparecer no relatório com atraso
  update ingresse_api_estado set ultimo_ok = now(), ultimo_erro = null, ultimo_total = p_total,
    desde = (select to_char(max(ingresse_hora_local(atualizado_em)) - interval '15 minutes', 'YYYY-MM-DD"T"HH24:MI:SS') from ingresse_pedidos) where id = 1;
end $$;

create or replace function public.ingresse_api_chamar() returns void language plpgsql security definer set search_path = public as $$
begin
  perform net.http_post(url := 'https://kjhjziinzlzakxyqtjhq.supabase.co/functions/v1/ingresse-sync', body := '{}'::jsonb,
    headers := jsonb_build_object('content-type', 'application/json',
      'authorization', 'Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImtqaGp6aWluemx6YWt4eXF0amhxIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTc4NjQ1OTUsImV4cCI6MjExMzQ0MDU5NX0.65tHPUcUXly6xbGgl6rxKRpC-Ye_4zkgKIPqBp6fSSI', -- chave pública, a mesma do config.js
      'x-sync-token', (select token from ingresse_api_estado where id = 1)), timeout_milliseconds := 55000);
end $$;

revoke all on function public.ingresse_api_receber(jsonb), public.ingresse_api_fim(text, int), public.ingresse_api_chamar(), public.ingresse_hora_local(text) from public, anon, authenticated;
grant execute on function public.ingresse_api_receber(jsonb), public.ingresse_api_fim(text, int) to service_role;
select cron.schedule('ingresse-api', '30 seconds', 'select public.ingresse_api_chamar()');
