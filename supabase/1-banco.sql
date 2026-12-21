-- =====================================================================
-- MAR'D PARATY — Agenda da Arena (Supabase)
-- Cole TUDO no Supabase > SQL Editor > New query > Run. Pode rodar de novo.
-- =====================================================================

-- ---------- CONFIGURAÇÕES (uma linha só) ----------
create table if not exists public.config (
  id int primary key default 1 check (id = 1),
  cancelar_ate_min int not null default 120,   -- cliente cancela até X min antes da aula
  reservar_ate_min int not null default 0,     -- reservas fecham X min antes da aula
  max_por_dia int,                             -- limite de aulas por pessoa por dia (vazio = sem limite)
  max_total int,                               -- limite de aulas por pessoa no evento (vazio = sem limite)
  aviso text                                   -- recado que aparece no topo do app
);
insert into public.config (id) values (1) on conflict (id) do nothing;

-- ---------- QUEM PODE AGENDAR ----------
create table if not exists public.habilitados (
  email text primary key check (email = lower(trim(email)) and email like '%_@_%'),
  nome text,
  ingresso text,
  ativo boolean not null default true,
  criado_em timestamptz not null default now()
);

-- ---------- AULAS / HORÁRIOS ----------
create table if not exists public.aulas (
  id uuid primary key default gen_random_uuid(),
  atividade text not null,
  categoria text not null default 'Esporte',
  inicio timestamptz not null,
  duracao_min int not null default 60 check (duracao_min > 0),
  vagas int not null check (vagas >= 0),
  local text default 'Beach Club',
  instrutor text,
  observacao text,
  ativa boolean not null default true,
  criado_em timestamptz not null default now()
);
create index if not exists aulas_inicio_idx on public.aulas (inicio);

-- ---------- RESERVAS ----------
create table if not exists public.reservas (
  id uuid primary key default gen_random_uuid(),
  aula_id uuid not null references public.aulas(id) on delete cascade,
  email text not null references public.habilitados(email) on delete cascade on update cascade,
  presente boolean not null default false,
  criada_em timestamptz not null default now(),
  unique (aula_id, email)
);
create index if not exists reservas_email_idx on public.reservas (email);

-- ---------- SESSÕES DOS CLIENTES ----------
create table if not exists public.sessoes (
  token uuid primary key default gen_random_uuid(),
  email text not null references public.habilitados(email) on delete cascade on update cascade,
  expira_em timestamptz not null default now() + interval '30 days'
);

-- ---------- EQUIPE (quem acessa o painel) ----------
create table if not exists public.admins (
  email text primary key
);

-- ---------- SEGURANÇA: ninguém acessa tabela direto, só a equipe ----------
alter table public.config      enable row level security;
alter table public.habilitados enable row level security;
alter table public.aulas       enable row level security;
alter table public.reservas    enable row level security;
alter table public.sessoes     enable row level security;
alter table public.admins      enable row level security;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins
                 where email = lower(coalesce(auth.jwt() ->> 'email', '')));
$$;

do $$
declare t text;
begin
  foreach t in array array['config','habilitados','aulas','reservas'] loop
    execute format('drop policy if exists equipe_tudo on public.%I', t);
    execute format('create policy equipe_tudo on public.%I for all to authenticated using (public.is_admin()) with check (public.is_admin())', t);
  end loop;
  drop policy if exists equipe_le on public.admins;
  create policy equipe_le on public.admins for select to authenticated using (public.is_admin());
end $$;

-- Resumo das aulas para o painel (respeita a segurança de quem consulta)
create or replace view public.aulas_resumo with (security_invoker = true) as
  select a.*, (select count(*) from public.reservas r where r.aula_id = a.id)::int as ocupadas
  from public.aulas a;

-- =====================================================================
-- FUNÇÕES DO APP DO CLIENTE
-- =====================================================================
create or replace function public._email_da_sessao(p_token uuid) returns text
language plpgsql security definer set search_path = public as $$
declare v_email text;
begin
  select s.email into v_email from public.sessoes s
    join public.habilitados h on h.email = s.email and h.ativo
   where s.token = p_token and s.expira_em > now();
  if v_email is null then raise exception 'SESSAO_EXPIRADA'; end if;
  return v_email;
end $$;

-- Login: e-mail da compra
create or replace function public.cliente_login(p_email text) returns json
language plpgsql security definer set search_path = public as $$
declare h public.habilitados; v_token uuid;
begin
  select * into h from public.habilitados
   where email = lower(trim(p_email)) and ativo;
  if h.email is null then
    perform pg_sleep(0.6);  -- atrasa tentativas em massa
    raise exception 'NAO_HABILITADO';
  end if;
  delete from public.sessoes where expira_em < now();
  insert into public.sessoes (email) values (h.email) returning token into v_token;
  return json_build_object('token', v_token, 'nome', h.nome);
end $$;

create or replace function public.cliente_sair(p_token uuid) returns void
language sql security definer set search_path = public as $$
  delete from public.sessoes where token = p_token;
$$;

-- Tudo que o app precisa: nome, regras e grade com vagas
create or replace function public.cliente_dados(p_token uuid) returns json
language plpgsql security definer set search_path = public as $$
declare v_email text; v_nome text; c public.config;
begin
  v_email := public._email_da_sessao(p_token);
  select nome into v_nome from public.habilitados where email = v_email;
  select * into c from public.config where id = 1;
  return json_build_object(
    'nome', v_nome,
    'config', json_build_object('cancelar_ate_min', c.cancelar_ate_min, 'reservar_ate_min', c.reservar_ate_min,
                                'max_por_dia', c.max_por_dia, 'max_total', c.max_total, 'aviso', c.aviso),
    'agora', now(),
    'aulas', coalesce((
      select json_agg(json_build_object(
        'id', a.id, 'atividade', a.atividade, 'categoria', a.categoria, 'inicio', a.inicio,
        'duracao_min', a.duracao_min, 'vagas', a.vagas, 'local', a.local, 'instrutor', a.instrutor,
        'observacao', a.observacao,
        'ocupadas', (select count(*) from public.reservas r where r.aula_id = a.id),
        'minha', exists (select 1 from public.reservas r where r.aula_id = a.id and r.email = v_email)
      ) order by a.inicio, a.atividade)
      from public.aulas a
      where a.ativa and a.inicio + make_interval(mins => a.duracao_min) > now() - interval '12 hours'
    ), '[]'::json)
  );
end $$;

create or replace function public.reservar(p_token uuid, p_aula uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_email text; a public.aulas; c public.config; v_ocup int; v_dia int; v_tot int;
begin
  v_email := public._email_da_sessao(p_token);
  select * into c from public.config where id = 1;
  select * into a from public.aulas where id = p_aula and ativa for update;  -- trava a aula: sem overbooking
  if a.id is null then raise exception 'AULA_NAO_ENCONTRADA'; end if;
  if now() > a.inicio - make_interval(mins => c.reservar_ate_min) then raise exception 'RESERVAS_ENCERRADAS'; end if;
  if exists (select 1 from public.reservas where aula_id = a.id and email = v_email) then raise exception 'JA_RESERVADO'; end if;
  select count(*) into v_ocup from public.reservas where aula_id = a.id;
  if v_ocup >= a.vagas then raise exception 'LOTADA'; end if;
  if exists (
    select 1 from public.reservas r join public.aulas o on o.id = r.aula_id
     where r.email = v_email
       and o.inicio < a.inicio + make_interval(mins => a.duracao_min)
       and a.inicio < o.inicio + make_interval(mins => o.duracao_min)
  ) then raise exception 'CONFLITO_HORARIO'; end if;
  if c.max_por_dia is not null then
    select count(*) into v_dia from public.reservas r join public.aulas o on o.id = r.aula_id
     where r.email = v_email
       and (o.inicio at time zone 'America/Sao_Paulo')::date = (a.inicio at time zone 'America/Sao_Paulo')::date;
    if v_dia >= c.max_por_dia then raise exception 'LIMITE_DIA'; end if;
  end if;
  if c.max_total is not null then
    select count(*) into v_tot from public.reservas where email = v_email;
    if v_tot >= c.max_total then raise exception 'LIMITE_TOTAL'; end if;
  end if;
  insert into public.reservas (aula_id, email) values (a.id, v_email);
end $$;

create or replace function public.cancelar(p_token uuid, p_aula uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_email text; a public.aulas; c public.config;
begin
  v_email := public._email_da_sessao(p_token);
  select * into c from public.config where id = 1;
  select * into a from public.aulas where id = p_aula;
  if a.id is null then raise exception 'AULA_NAO_ENCONTRADA'; end if;
  if now() > a.inicio - make_interval(mins => c.cancelar_ate_min) then raise exception 'CANCELAMENTO_ENCERRADO'; end if;
  delete from public.reservas where aula_id = a.id and email = v_email;
end $$;

-- Quem pode chamar o quê
revoke all on function public._email_da_sessao(uuid) from public, anon, authenticated;
revoke all on function public.cliente_login(text), public.cliente_sair(uuid), public.cliente_dados(uuid),
                       public.reservar(uuid, uuid), public.cancelar(uuid, uuid) from public;
grant execute on function public.cliente_login(text), public.cliente_sair(uuid), public.cliente_dados(uuid),
                          public.reservar(uuid, uuid), public.cancelar(uuid, uuid) to anon, authenticated;
grant execute on function public.is_admin() to authenticated;
grant select on public.aulas_resumo to authenticated;

-- =====================================================================
-- EQUIPE: troque pelos e-mails de quem vai usar o painel e rode de novo
-- (crie os mesmos e-mails em Authentication > Users > Add user)
-- =====================================================================
insert into public.admins (email) values ('marketing@suttonsp.com.br') on conflict do nothing;
