-- =====================================================================
-- MAR'D PARATY — Regras por tipo e quantidade de ingresso
--  * Passaporte: agenda aulas de 26/12 a 02/01
--  * Mini pacote: agenda aulas de 29/12 a 02/01
--  * Cada e-mail agenda, por aula, até a quantidade de ingressos válidos naquele dia
--  * No mesmo horário, o total de pessoas nas reservas não passa da quantidade de ingressos
-- =====================================================================

-- Tipos de ingresso e período de acesso
create table if not exists public.tipos_ingresso (
  tipo text primary key,
  acesso_inicio date not null,
  acesso_fim date not null
);
insert into public.tipos_ingresso (tipo, acesso_inicio, acesso_fim) values
  ('Passaporte', '2026-12-26', '2027-01-02'),
  ('Mini pacote', '2026-12-29', '2027-01-02')
on conflict (tipo) do update set acesso_inicio = excluded.acesso_inicio, acesso_fim = excluded.acesso_fim;

-- Quantos ingressos de cada tipo cada e-mail tem
create table if not exists public.ingressos (
  email text not null references public.habilitados(email) on delete cascade on update cascade,
  tipo text not null references public.tipos_ingresso(tipo) on update cascade,
  qtd int not null check (qtd >= 0),
  primary key (email, tipo)
);

-- Cada reserva pode ser para mais de uma pessoa
alter table public.reservas add column if not exists lugares int not null default 1 check (lugares >= 1);

alter table public.tipos_ingresso enable row level security;
alter table public.ingressos enable row level security;
drop policy if exists equipe_tudo on public.tipos_ingresso;
create policy equipe_tudo on public.tipos_ingresso for all to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));
drop policy if exists equipe_tudo on public.ingressos;
create policy equipe_tudo on public.ingressos for all to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));

-- Vagas ocupadas = soma das pessoas das reservas
create or replace view public.aulas_resumo with (security_invoker = true) as
  select a.*, coalesce((select sum(r.lugares) from public.reservas r where r.aula_id = a.id), 0)::int as ocupadas
  from public.aulas a;
revoke all on public.aulas_resumo from anon;
grant select on public.aulas_resumo to authenticated;

-- Quantas pessoas um e-mail pode levar numa aula de determinado dia
create or replace function public._direito(p_email text, p_dia date) returns int
language sql stable security definer set search_path = public as $$
  select coalesce(sum(i.qtd), 0)::int
    from public.ingressos i join public.tipos_ingresso t on t.tipo = i.tipo
   where i.email = p_email and p_dia between t.acesso_inicio and t.acesso_fim;
$$;
revoke all on function public._direito(text, date) from public, anon, authenticated;

-- Login: só entra quem tem ao menos um ingresso que dá direito às atividades
create or replace function public.cliente_login(p_email text) returns json
language plpgsql security definer set search_path = public as $$
declare h public.habilitados; v_token uuid;
begin
  select * into h from public.habilitados where email = lower(trim(p_email)) and ativo;
  if h.email is null or not exists (select 1 from public.ingressos where email = h.email and qtd > 0) then
    perform pg_sleep(0.6);
    raise exception 'NAO_HABILITADO';
  end if;
  delete from public.sessoes where expira_em < now();
  insert into public.sessoes (email) values (h.email) returning token into v_token;
  return json_build_object('token', v_token, 'nome', h.nome);
end $$;

-- Dados do app: só as aulas dos dias a que a pessoa tem direito
drop function if exists public.cliente_dados(uuid);
create or replace function public.cliente_dados(p_token uuid) returns json
language plpgsql security definer set search_path = public as $$
declare v_email text; v_nome text; c public.config;
begin
  v_email := public._email_da_sessao(p_token);
  select nome into v_nome from public.habilitados where email = v_email;
  select * into c from public.config where id = 1;
  return json_build_object(
    'nome', v_nome,
    'ingressos', coalesce((select json_agg(json_build_object('tipo', tipo, 'qtd', qtd) order by tipo)
                           from public.ingressos where email = v_email and qtd > 0), '[]'::json),
    'config', json_build_object('cancelar_ate_min', c.cancelar_ate_min, 'reservar_ate_min', c.reservar_ate_min,
                                'max_por_dia', c.max_por_dia, 'max_total', c.max_total, 'aviso', c.aviso),
    'agora', now(),
    'aulas', coalesce((
      select json_agg(x order by x.inicio, x.atividade) from (
        select a.id, a.atividade, a.categoria, a.inicio, a.duracao_min, a.vagas, a.local, a.instrutor, a.observacao,
               coalesce((select sum(r.lugares) from public.reservas r where r.aula_id = a.id), 0)::int as ocupadas,
               coalesce((select r.lugares from public.reservas r where r.aula_id = a.id and r.email = v_email), 0) as meus_lugares,
               public._direito(v_email, (a.inicio at time zone 'America/Sao_Paulo')::date) as direito
          from public.aulas a
         where a.ativa and a.inicio + make_interval(mins => a.duracao_min) > now() - interval '12 hours'
      ) x where x.direito > 0 or x.meus_lugares > 0
    ), '[]'::json)
  );
end $$;

-- Reservar para N pessoas
drop function if exists public.reservar(uuid, uuid);
create or replace function public.reservar(p_token uuid, p_aula uuid, p_lugares int default 1) returns void
language plpgsql security definer set search_path = public as $$
declare v_email text; a public.aulas; c public.config; v_ocup int; v_dia int; v_tot int; v_dir int; v_conf text; v_usados int;
begin
  v_email := public._email_da_sessao(p_token);
  if p_lugares is null or p_lugares < 1 then raise exception 'LUGARES_INVALIDOS'; end if;
  select * into c from public.config where id = 1;
  select * into a from public.aulas where id = p_aula and ativa for update;
  if a.id is null then raise exception 'AULA_NAO_ENCONTRADA'; end if;
  if now() > a.inicio - make_interval(mins => c.reservar_ate_min) then raise exception 'RESERVAS_ENCERRADAS'; end if;
  v_dir := public._direito(v_email, (a.inicio at time zone 'America/Sao_Paulo')::date);
  if v_dir = 0 then raise exception 'SEM_DIREITO_DIA'; end if;
  if p_lugares > v_dir then raise exception 'ACIMA_DO_DIREITO'; end if;
  if exists (select 1 from public.reservas where aula_id = a.id and email = v_email) then raise exception 'JA_RESERVADO'; end if;
  -- No mesmo horário, a soma de pessoas em todas as reservas não pode passar dos ingressos válidos
  select coalesce(sum(r.lugares), 0),
         string_agg(o.atividade || ' às ' || to_char(o.inicio at time zone 'America/Sao_Paulo', 'HH24:MI')
                    || case when r.lugares > 1 then ' (' || r.lugares || ' pessoas)' else '' end, ', ')
    into v_usados, v_conf
    from public.reservas r join public.aulas o on o.id = r.aula_id
   where r.email = v_email
     and o.inicio < a.inicio + make_interval(mins => a.duracao_min)
     and a.inicio < o.inicio + make_interval(mins => o.duracao_min);
  if v_usados > 0 and v_usados + p_lugares > v_dir then
    raise exception 'CONFLITO_HORARIO|%|%', v_conf, greatest(v_dir - v_usados, 0);
  end if;
  select coalesce(sum(lugares), 0) into v_ocup from public.reservas where aula_id = a.id;
  if v_ocup >= a.vagas then raise exception 'LOTADA'; end if;
  if v_ocup + p_lugares > a.vagas then raise exception 'VAGAS_INSUFICIENTES|%', a.vagas - v_ocup; end if;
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
  insert into public.reservas (aula_id, email, lugares) values (a.id, v_email, p_lugares);
end $$;

revoke all on function public.cliente_dados(uuid), public.reservar(uuid, uuid, int), public.cliente_login(text) from public;
grant execute on function public.cliente_dados(uuid), public.reservar(uuid, uuid, int), public.cliente_login(text) to anon, authenticated;
