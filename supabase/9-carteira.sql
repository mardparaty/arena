-- MAR'D PARATY — Carteira: até N aulas por pessoa por dia (config.max_por_dia).
-- Escuna, Caiaque e Wakeboard (aulas exclusivas) não contam no limite.
CREATE OR REPLACE FUNCTION public.definir_inscritos(p_token uuid, p_aula uuid, p_cadastros uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
      if v_conf is not null then raise exception 'CONFLITO_HORARIO|%|%', pk.nome, v_conf; end if;
      if c.max_por_dia is not null and a.tipo_exigido is null then
        select count(*) into v_n from public.reservas r join public.aulas o on o.id = r.aula_id
         where r.cadastro_id = pk.id and o.tipo_exigido is null and (o.inicio at time zone 'America/Sao_Paulo')::date = v_dia;
        if v_n >= c.max_por_dia then raise exception 'LIMITE_DIA|%|%', pk.nome, c.max_por_dia; end if;
      end if;
      if c.max_total is not null then
        select count(*) into v_n from public.reservas where cadastro_id = pk.id;
        if v_n >= c.max_total then raise exception 'LIMITE_TOTAL|%', pk.nome; end if;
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
end $function$;

update public.config set max_por_dia = 4 where id = 1;
