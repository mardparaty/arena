-- =====================================================================
-- Aulas exclusivas de um tipo de ingresso (ex.: Sunset na Escuna só para quem comprou o Passeio de Escuna)
-- Ingressos "exclusivos" (Escuna) só valem para as aulas que exigem esse tipo.
-- =====================================================================
alter table public.tipos_ingresso add column if not exists exclusivo boolean not null default false;
insert into public.tipos_ingresso (tipo, acesso_inicio, acesso_fim, exclusivo) values ('Escuna', '2026-12-30', '2026-12-30', true)
on conflict (tipo) do update set exclusivo = true;
alter table public.aulas add column if not exists tipo_exigido text references public.tipos_ingresso(tipo) on update cascade;

drop view if exists public.aulas_resumo;
create view public.aulas_resumo with (security_invoker = true) as
  select a.*, coalesce((select sum(r.lugares) from public.reservas r where r.aula_id = a.id), 0)::int as ocupadas
  from public.aulas a;
revoke all on public.aulas_resumo from anon;
grant select on public.aulas_resumo to authenticated;

create or replace function public._direito_aula(p_email text, p_tipo_exigido text, p_dia date) returns int
language sql stable security definer set search_path = public as $$
  select coalesce(sum(i.qtd), 0)::int
    from public.ingressos i join public.tipos_ingresso t on t.tipo = i.tipo
   where i.email = p_email
     and case when p_tipo_exigido is not null then i.tipo = p_tipo_exigido
              else not t.exclusivo and p_dia between t.acesso_inicio and t.acesso_fim end;
$$;
revoke all on function public._direito_aula(text, text, date) from public, anon, authenticated;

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
        select a.id, a.tipo_exigido, a.atividade, a.categoria, a.inicio, a.duracao_min, a.vagas, a.local, a.instrutor, a.observacao,
               coalesce((select sum(r.lugares) from public.reservas r where r.aula_id = a.id), 0)::int as ocupadas,
               coalesce((select r.lugares from public.reservas r where r.aula_id = a.id and r.email = v_email), 0) as meus_lugares,
               public._direito_aula(v_email, a.tipo_exigido, (a.inicio at time zone 'America/Sao_Paulo')::date) as direito
          from public.aulas a
         where a.ativa and a.inicio + make_interval(mins => a.duracao_min) > now() - interval '12 hours'
      ) x where x.direito > 0 or x.meus_lugares > 0
    ), '[]'::json)
  );
end $$;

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
  v_dir := public._direito_aula(v_email, a.tipo_exigido, (a.inicio at time zone 'America/Sao_Paulo')::date);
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

create or replace function public.alterar_lugares(p_token uuid, p_aula uuid, p_lugares int) returns void
language plpgsql security definer set search_path = public as $$
declare v_email text; a public.aulas; c public.config; v_atual int; v_ocup int; v_dir int; v_usados int; v_conf text;
begin
  v_email := public._email_da_sessao(p_token);
  if p_lugares is null or p_lugares < 1 then raise exception 'LUGARES_INVALIDOS'; end if;
  select * into c from public.config where id = 1;
  select * into a from public.aulas where id = p_aula for update;
  if a.id is null then raise exception 'AULA_NAO_ENCONTRADA'; end if;
  select lugares into v_atual from public.reservas where aula_id = a.id and email = v_email;
  if v_atual is null then raise exception 'RESERVA_NAO_ENCONTRADA'; end if;
  if p_lugares = v_atual then return; end if;
  if p_lugares < v_atual then
    if now() > a.inicio - make_interval(mins => c.cancelar_ate_min) then raise exception 'CANCELAMENTO_ENCERRADO'; end if;
  else
    if not a.ativa then raise exception 'AULA_NAO_ENCONTRADA'; end if;
    if now() > a.inicio - make_interval(mins => c.reservar_ate_min) then raise exception 'RESERVAS_ENCERRADAS'; end if;
    v_dir := public._direito_aula(v_email, a.tipo_exigido, (a.inicio at time zone 'America/Sao_Paulo')::date);
    if p_lugares > v_dir then raise exception 'ACIMA_DO_DIREITO'; end if;
    select coalesce(sum(r.lugares), 0),
           string_agg(o.atividade || ' às ' || to_char(o.inicio at time zone 'America/Sao_Paulo', 'HH24:MI')
                      || case when r.lugares > 1 then ' (' || r.lugares || ' pessoas)' else '' end, ', ')
      into v_usados, v_conf
      from public.reservas r join public.aulas o on o.id = r.aula_id
     where r.email = v_email and o.id <> a.id
       and o.inicio < a.inicio + make_interval(mins => a.duracao_min)
       and a.inicio < o.inicio + make_interval(mins => o.duracao_min);
    if v_usados + p_lugares > v_dir then
      raise exception 'CONFLITO_HORARIO|%|%', v_conf, greatest(v_dir - v_usados - v_atual, 0);
    end if;
    select coalesce(sum(lugares), 0) into v_ocup from public.reservas where aula_id = a.id;
    if v_ocup - v_atual + p_lugares > a.vagas then raise exception 'VAGAS_INSUFICIENTES|%', greatest(a.vagas - v_ocup, 0); end if;
  end if;
  update public.reservas set lugares = p_lugares where aula_id = a.id and email = v_email;
end $$;

revoke all on function public.cliente_dados(uuid), public.reservar(uuid, uuid, int), public.alterar_lugares(uuid, uuid, int) from public;
grant execute on function public.cliente_dados(uuid), public.reservar(uuid, uuid, int), public.alterar_lugares(uuid, uuid, int) to anon, authenticated;

-- Sunset na Escuna: visível e exclusivo para quem tem ingresso de Escuna
update public.aulas set ativa = true, tipo_exigido = 'Escuna', vagas = 24,
       observacao = 'Exclusivo para quem comprou o Passeio de Escuna. Saída do Beach Club.'
 where atividade = 'Sunset na Escuna';
