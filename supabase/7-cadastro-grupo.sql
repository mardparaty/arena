-- =====================================================================
-- Cadastro em grupo: ao informar o e-mail, o app mostra quantos ingressos ele tem
-- e pede o nome de todos os participantes de uma vez.
-- =====================================================================

-- Quantos cadastros o e-mail permite e quantos já existem
create or replace function public.cliente_verificar(p_email text) returns json
language plpgsql security definer set search_path = public as $$
declare v_email text := lower(trim(p_email)); v_lim int := 0;
begin
  if exists (select 1 from public.habilitados where email = v_email and ativo) then v_lim := public._limite_cadastros(v_email); end if;
  if v_lim = 0 then perform pg_sleep(0.6); raise exception 'NAO_HABILITADO'; end if;
  return json_build_object('limite', v_lim, 'cadastrados', (select count(*) from public.cadastros where email = v_email));
end $$;

-- Cadastra quem está entrando (primeiro da lista, WhatsApp obrigatório) e os demais participantes (WhatsApp opcional)
create or replace function public.cliente_cadastrar_grupo(p_email text, p_pessoas jsonb) returns json
language plpgsql security definer set search_path = public as $$
declare v_email text := lower(trim(p_email)); h public.habilitados; v_lim int; v_qtd int; v_n int; p jsonb; i int := 0;
        v_nome text; v_tel text; v_tels text[] := '{}'; v_id uuid; v_primeiro uuid; v_primeiro_nome text;
begin
  select * into h from public.habilitados where email = v_email and ativo for update;
  v_lim := case when h.email is null then 0 else public._limite_cadastros(v_email) end;
  if v_lim = 0 then perform pg_sleep(0.6); raise exception 'NAO_HABILITADO'; end if;
  v_n := coalesce(jsonb_array_length(p_pessoas), 0);
  if v_n = 0 then raise exception 'NOME_INVALIDO'; end if;
  select count(*) into v_qtd from public.cadastros where email = v_email;
  if v_qtd + v_n > v_lim then raise exception 'LIMITE_CADASTROS|%|%', v_lim, v_qtd; end if;
  for p in select * from jsonb_array_elements(p_pessoas) loop
    i := i + 1;
    v_nome := regexp_replace(trim(coalesce(p->>'nome', '')), '\s+', ' ', 'g');
    v_tel := public._tel(p->>'telefone');
    if v_nome !~ '\S+\s+\S+' then raise exception 'NOME_INVALIDO|%', i; end if;
    if i = 1 and length(v_tel) not in (10, 11) then raise exception 'TELEFONE_INVALIDO|1'; end if;
    if v_tel <> '' then
      if length(v_tel) not in (10, 11) then raise exception 'TELEFONE_INVALIDO|%', i; end if;
      if v_tel = any(v_tels) then raise exception 'TELEFONE_REPETIDO|%', i; end if;
      if exists (select 1 from public.cadastros where email = v_email and telefone = v_tel) then
        raise exception '%', case when i = 1 then 'JA_CADASTRADO' else 'TELEFONE_REPETIDO|' || i end;
      end if;
      v_tels := v_tels || v_tel;
    end if;
    insert into public.cadastros (email, nome, telefone) values (v_email, v_nome, v_tel) returning id into v_id;
    if i = 1 then v_primeiro := v_id; v_primeiro_nome := v_nome; end if;
  end loop;
  return json_build_object('token', public._nova_sessao(v_primeiro, v_email), 'nome', v_primeiro_nome);
end $$;

-- Quem já entrou pode completar o nome (e o WhatsApp) de um participante cadastrado sem telefone
create or replace function public.cliente_atualizar_pessoa(p_token uuid, p_cadastro uuid, p_nome text, p_telefone text) returns void
language plpgsql security definer set search_path = public as $$
declare me public.cadastros; v_nome text := regexp_replace(trim(coalesce(p_nome, '')), '\s+', ' ', 'g'); v_tel text := public._tel(p_telefone);
begin
  me := public._sessao(p_token);
  if not exists (select 1 from public.cadastros where id = p_cadastro and email = me.email) then raise exception 'PESSOA_INVALIDA'; end if;
  if v_nome !~ '\S+\s+\S+' then raise exception 'NOME_INVALIDO'; end if;
  if v_tel <> '' and length(v_tel) not in (10, 11) then raise exception 'TELEFONE_INVALIDO'; end if;
  if v_tel <> '' and exists (select 1 from public.cadastros where email = me.email and telefone = v_tel and id <> p_cadastro) then raise exception 'TELEFONE_REPETIDO'; end if;
  update public.cadastros set nome = v_nome, telefone = case when v_tel <> '' then v_tel else telefone end where id = p_cadastro;
end $$;

-- cliente_dados passa a informar se cada pessoa tem WhatsApp cadastrado
create or replace function public.cliente_dados(p_token uuid) returns json
language plpgsql security definer set search_path = public as $$
declare me public.cadastros; c public.config;
begin
  me := public._sessao(p_token);
  select * into c from public.config where id = 1;
  return json_build_object(
    'eu', json_build_object('id', me.id, 'nome', me.nome, 'email', me.email),
    'pessoas', coalesce((select json_agg(json_build_object('id', k.id, 'nome', k.nome, 'tem_whatsapp', k.telefone <> '') order by k.criado_em)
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

revoke all on function public.cliente_verificar(text), public.cliente_cadastrar_grupo(text, jsonb), public.cliente_atualizar_pessoa(uuid, uuid, text, text) from public;
grant execute on function public.cliente_verificar(text), public.cliente_cadastrar_grupo(text, jsonb), public.cliente_atualizar_pessoa(uuid, uuid, text, text) to anon, authenticated;

-- Quem já entrou cadastra mais um participante do mesmo e-mail (WhatsApp opcional)
create or replace function public.cliente_adicionar_pessoa(p_token uuid, p_nome text, p_telefone text) returns void
language plpgsql security definer set search_path = public as $$
declare me public.cadastros; v_nome text := regexp_replace(trim(coalesce(p_nome, '')), '\s+', ' ', 'g'); v_tel text := public._tel(p_telefone); v_lim int; v_qtd int;
begin
  me := public._sessao(p_token);
  perform 1 from public.habilitados where email = me.email for update;
  v_lim := public._limite_cadastros(me.email);
  select count(*) into v_qtd from public.cadastros where email = me.email;
  if v_qtd >= v_lim then raise exception 'LIMITE_CADASTROS|%|%', v_lim, v_qtd; end if;
  if v_nome !~ '\S+\s+\S+' then raise exception 'NOME_INVALIDO'; end if;
  if v_tel <> '' and length(v_tel) not in (10, 11) then raise exception 'TELEFONE_INVALIDO'; end if;
  if v_tel <> '' and exists (select 1 from public.cadastros where email = me.email and telefone = v_tel) then raise exception 'TELEFONE_REPETIDO'; end if;
  insert into public.cadastros (email, nome, telefone) values (me.email, v_nome, v_tel);
end $$;
revoke all on function public.cliente_adicionar_pessoa(uuid, text, text) from public;
grant execute on function public.cliente_adicionar_pessoa(uuid, text, text) to anon, authenticated;
