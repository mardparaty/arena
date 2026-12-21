-- =====================================================================
-- MAR'D PARATY — Cadastro de cada pessoa (nome, WhatsApp, e-mail da compra)
--  * Cada e-mail pode ter tantos cadastros quantos ingressos tiver
--  * Login: e-mail + WhatsApp do cadastro
--  * Cada reserva é de uma pessoa (cadastro); quem entra escolhe quem vai entre os cadastros do mesmo e-mail
-- =====================================================================

create table if not exists public.cadastros (
  id uuid primary key default gen_random_uuid(),
  email text not null references public.habilitados(email) on delete cascade on update cascade,
  nome text not null,
  telefone text not null default '',
  criado_em timestamptz not null default now()
);
create unique index if not exists cadastros_email_tel_uk on public.cadastros (email, telefone) where telefone <> '';
create index if not exists cadastros_email_idx on public.cadastros (email);
alter table public.cadastros enable row level security;
drop policy if exists equipe_tudo on public.cadastros;
create policy equipe_tudo on public.cadastros for all to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));

-- Sessões e reservas passam a ser por pessoa (as reservas de teste anteriores são apagadas)
delete from public.sessoes;
delete from public.reservas;
alter table public.sessoes add column if not exists cadastro_id uuid references public.cadastros(id) on delete cascade;
alter table public.reservas add column if not exists cadastro_id uuid references public.cadastros(id) on delete cascade;
alter table public.reservas alter column cadastro_id set not null;
alter table public.reservas drop constraint if exists reservas_aula_id_email_key;
create unique index if not exists reservas_aula_cadastro_uk on public.reservas (aula_id, cadastro_id);
create index if not exists reservas_cadastro_idx on public.reservas (cadastro_id);

-- Funções antigas (login só por e-mail e reserva por quantidade) deixam de existir
drop function if exists public.cliente_login(text);
drop function if exists public.cliente_dados(uuid);
drop function if exists public.reservar(uuid, uuid, int);
drop function if exists public.alterar_lugares(uuid, uuid, int);
drop function if exists public.cancelar(uuid, uuid);
drop function if exists public._email_da_sessao(uuid);

-- Telefone só com números, sem o 55 do país
create or replace function public._tel(t text) returns text language sql immutable as $$
  select case when length(d) in (12, 13) and d like '55%' then substr(d, 3) else d end
    from (select regexp_replace(coalesce(t, ''), '[^0-9]', '', 'g') d) x;
$$;

-- Quantos cadastros um e-mail pode ter: o maior número de ingressos válidos em um mesmo dia (ou de escuna)
create or replace function public._limite_cadastros(p_email text) returns int
language sql stable security definer set search_path = public as $$
  select greatest(
    coalesce((select max(public._direito_aula(p_email, null, d::date))
                from generate_series(date '2026-12-26', date '2027-01-02', interval '1 day') d), 0),
    coalesce((select max(i.qtd) from public.ingressos i join public.tipos_ingresso t on t.tipo = i.tipo
               where i.email = p_email and t.exclusivo), 0))::int;
$$;

create or replace function public._sessao(p_token uuid) returns public.cadastros
language plpgsql security definer set search_path = public as $$
declare c public.cadastros;
begin
  select k.* into c from public.sessoes s
    join public.cadastros k on k.id = s.cadastro_id
    join public.habilitados h on h.email = k.email and h.ativo
   where s.token = p_token and s.expira_em > now();
  if c.id is null then raise exception 'SESSAO_EXPIRADA'; end if;
  return c;
end $$;

create or replace function public._nova_sessao(p_cadastro uuid, p_email text) returns uuid
language plpgsql security definer set search_path = public as $$
declare v uuid;
begin
  delete from public.sessoes where expira_em < now();
  insert into public.sessoes (email, cadastro_id) values (p_email, p_cadastro) returning token into v;
  return v;
end $$;

-- Primeiro acesso: cadastro
create or replace function public.cliente_cadastrar(p_nome text, p_telefone text, p_email text) returns json
language plpgsql security definer set search_path = public as $$
declare v_email text := lower(trim(p_email)); v_nome text := regexp_replace(trim(coalesce(p_nome, '')), '\s+', ' ', 'g');
        v_tel text := public._tel(p_telefone); h public.habilitados; v_lim int; v_qtd int; v_id uuid;
begin
  select * into h from public.habilitados where email = v_email and ativo for update;
  v_lim := case when h.email is null then 0 else public._limite_cadastros(v_email) end;
  if v_lim = 0 then perform pg_sleep(0.6); raise exception 'NAO_HABILITADO'; end if;
  if v_nome !~ '\S+\s+\S+' then raise exception 'NOME_INVALIDO'; end if;
  if length(v_tel) not in (10, 11) then raise exception 'TELEFONE_INVALIDO'; end if;
  if exists (select 1 from public.cadastros where email = v_email and telefone = v_tel) then raise exception 'JA_CADASTRADO'; end if;
  select count(*) into v_qtd from public.cadastros where email = v_email;
  if v_qtd >= v_lim then raise exception 'LIMITE_CADASTROS|%', v_lim; end if;
  insert into public.cadastros (email, nome, telefone) values (v_email, v_nome, v_tel) returning id into v_id;
  return json_build_object('token', public._nova_sessao(v_id, v_email), 'nome', v_nome);
end $$;

-- Próximos acessos: e-mail + WhatsApp
create or replace function public.cliente_entrar(p_email text, p_telefone text) returns json
language plpgsql security definer set search_path = public as $$
declare c public.cadastros; v_email text := lower(trim(p_email));
begin
  select k.* into c from public.cadastros k join public.habilitados h on h.email = k.email and h.ativo
   where k.email = v_email and k.telefone = public._tel(p_telefone) and k.telefone <> '';
  if c.id is null then
    perform pg_sleep(0.6);
    if exists (select 1 from public.habilitados where email = v_email and ativo) and public._limite_cadastros(v_email) > 0
      then raise exception 'CADASTRO_NAO_ENCONTRADO';
      else raise exception 'NAO_HABILITADO';
    end if;
  end if;
  return json_build_object('token', public._nova_sessao(c.id, c.email), 'nome', c.nome);
end $$;

create or replace function public.cliente_sair(p_token uuid) returns void
language sql security definer set search_path = public as $$
  delete from public.sessoes where token = p_token;
$$;

create or replace function public.cliente_dados(p_token uuid) returns json
language plpgsql security definer set search_path = public as $$
declare me public.cadastros; c public.config;
begin
  me := public._sessao(p_token);
  select * into c from public.config where id = 1;
  return json_build_object(
    'eu', json_build_object('id', me.id, 'nome', me.nome, 'email', me.email),
    'pessoas', coalesce((select json_agg(json_build_object('id', k.id, 'nome', k.nome) order by k.criado_em)
                         from public.cadastros k where k.email = me.email), '[]'::json),
    'limite_cadastros', public._limite_cadastros(me.email),
    'ingressos', coalesce((select json_agg(json_build_object('tipo', tipo, 'qtd', qtd) order by tipo)
                           from public.ingressos where email = me.email and qtd > 0), '[]'::json),
    'config', json_build_object('cancelar_ate_min', c.cancelar_ate_min, 'reservar_ate_min', c.reservar_ate_min,
                                'max_por_dia', c.max_por_dia, 'max_total', c.max_total, 'aviso', c.aviso),
    'agora', now(),
    'aulas', coalesce((
      select json_agg(x order by x.inicio, x.atividade) from (
        select a.id, a.tipo_exigido, a.atividade, a.categoria, a.inicio, a.duracao_min, a.vagas, a.local, a.instrutor, a.observacao,
               (select count(*) from public.reservas r where r.aula_id = a.id)::int as ocupadas,
               coalesce((select json_agg(r.cadastro_id) from public.reservas r where r.aula_id = a.id and r.email = me.email), '[]'::json) as inscritos,
               public._direito_aula(me.email, a.tipo_exigido, (a.inicio at time zone 'America/Sao_Paulo')::date) as direito
          from public.aulas a
         where a.ativa and a.inicio + make_interval(mins => a.duracao_min) > now() - interval '12 hours'
      ) x where x.direito > 0 or json_array_length(x.inscritos) > 0
    ), '[]'::json)
  );
end $$;

-- Define quem (entre os cadastros do mesmo e-mail) vai numa aula: inclui e tira pessoas de uma vez
create or replace function public.definir_inscritos(p_token uuid, p_aula uuid, p_cadastros uuid[]) returns void
language plpgsql security definer set search_path = public as $$
declare me public.cadastros; a public.aulas; c public.config; v_dia date; v_novos uuid[]; v_saem uuid[]; v_entram uuid[];
        v_dir int; v_usando int; v_ocup int; pk public.cadastros; v_conf text; v_n int;
begin
  me := public._sessao(p_token);
  select * into c from public.config where id = 1;
  select * into a from public.aulas where id = p_aula for update;
  if a.id is null then raise exception 'AULA_NAO_ENCONTRADA'; end if;
  v_dia := (a.inicio at time zone 'America/Sao_Paulo')::date;
  select coalesce(array_agg(distinct x), '{}') into v_novos from unnest(coalesce(p_cadastros, '{}'::uuid[])) x;
  if exists (select 1 from unnest(v_novos) x where not exists (select 1 from public.cadastros kk where kk.id = x and kk.email = me.email))
    then raise exception 'PESSOA_INVALIDA'; end if;
  select coalesce(array_agg(cadastro_id), '{}') into v_saem from public.reservas
   where aula_id = a.id and email = me.email and not (cadastro_id = any(v_novos));
  select coalesce(array_agg(x), '{}') into v_entram from unnest(v_novos) x
   where not exists (select 1 from public.reservas r where r.aula_id = a.id and r.cadastro_id = x);

  if cardinality(v_saem) > 0 and now() > a.inicio - make_interval(mins => c.cancelar_ate_min) then raise exception 'CANCELAMENTO_ENCERRADO'; end if;

  if cardinality(v_entram) > 0 then
    if not a.ativa then raise exception 'AULA_NAO_ENCONTRADA'; end if;
    if now() > a.inicio - make_interval(mins => c.reservar_ate_min) then raise exception 'RESERVAS_ENCERRADAS'; end if;
    v_dir := public._direito_aula(me.email, a.tipo_exigido, v_dia);
    if v_dir = 0 then raise exception 'SEM_DIREITO_DIA'; end if;
    -- pessoas diferentes do e-mail usando ingressos nesse dia (ou na escuna) não podem passar da quantidade de ingressos
    select count(*) into v_usando from (
      select r.cadastro_id from public.reservas r join public.aulas o on o.id = r.aula_id
       where r.email = me.email and o.id <> a.id
         and case when a.tipo_exigido is not null then o.tipo_exigido = a.tipo_exigido
                  else o.tipo_exigido is null and (o.inicio at time zone 'America/Sao_Paulo')::date = v_dia end
      union select unnest(v_novos)) p;
    if v_usando > v_dir then raise exception 'ACIMA_DO_DIREITO|%', v_dir; end if;
    -- cada pessoa só pode estar em uma aula por horário
    for pk in select * from public.cadastros where id = any(v_entram) loop
      select o.atividade || ' às ' || to_char(o.inicio at time zone 'America/Sao_Paulo', 'HH24:MI') into v_conf
        from public.reservas r join public.aulas o on o.id = r.aula_id
       where r.cadastro_id = pk.id and o.id <> a.id
         and o.inicio < a.inicio + make_interval(mins => a.duracao_min)
         and a.inicio < o.inicio + make_interval(mins => o.duracao_min)
       limit 1;
      if v_conf is not null then raise exception 'CONFLITO_HORARIO|%|%', split_part(pk.nome, ' ', 1), v_conf; end if;
      if c.max_por_dia is not null then
        select count(*) into v_n from public.reservas r join public.aulas o on o.id = r.aula_id
         where r.cadastro_id = pk.id and (o.inicio at time zone 'America/Sao_Paulo')::date = v_dia;
        if v_n >= c.max_por_dia then raise exception 'LIMITE_DIA|%', split_part(pk.nome, ' ', 1); end if;
      end if;
      if c.max_total is not null then
        select count(*) into v_n from public.reservas where cadastro_id = pk.id;
        if v_n >= c.max_total then raise exception 'LIMITE_TOTAL|%', split_part(pk.nome, ' ', 1); end if;
      end if;
    end loop;
    select count(*) into v_ocup from public.reservas where aula_id = a.id;
    if v_ocup - cardinality(v_saem) + cardinality(v_entram) > a.vagas then
      if v_ocup - cardinality(v_saem) >= a.vagas then raise exception 'LOTADA'; end if;
      raise exception 'VAGAS_INSUFICIENTES|%', a.vagas - v_ocup + cardinality(v_saem);
    end if;
  end if;

  delete from public.reservas where aula_id = a.id and cadastro_id = any(v_saem);
  insert into public.reservas (aula_id, email, cadastro_id, lugares)
    select a.id, me.email, x, 1 from unnest(v_entram) x;
end $$;

revoke all on function public._tel(text), public._limite_cadastros(text), public._sessao(uuid), public._nova_sessao(uuid, text) from public, anon, authenticated;
revoke all on function public.cliente_cadastrar(text, text, text), public.cliente_entrar(text, text), public.cliente_sair(uuid),
                       public.cliente_dados(uuid), public.definir_inscritos(uuid, uuid, uuid[]) from public;
grant execute on function public.cliente_cadastrar(text, text, text), public.cliente_entrar(text, text), public.cliente_sair(uuid),
                          public.cliente_dados(uuid), public.definir_inscritos(uuid, uuid, uuid[]) to anon, authenticated;
