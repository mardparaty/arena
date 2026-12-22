-- MAR'D PARATY — Opções dentro de uma aula (ex.: Stand Up ou Caiaque), cada uma com suas vagas.
alter table public.aulas add column if not exists opcoes jsonb;      -- [{"nome":"Stand Up","vagas":5}, ...]
alter table public.reservas add column if not exists opcao text;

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
    if a.opcoes is not null and coalesce(current_setting('mard.via_opcoes', true), '') <> '1' then raise exception 'ESCOLHA_OPCAO'; end if;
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

CREATE OR REPLACE FUNCTION public.cliente_dados(p_token uuid)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
               coalesce((select json_object_agg(r.cadastro_id, r.opcao) from public.reservas r where r.aula_id = a.id and r.email = me.email and r.opcao is not null), '{}'::json) as minhas_opcoes,
               (select json_agg(json_build_object('nome', op->>'nome', 'vagas', (op->>'vagas')::int,
                        'ocupadas', (select count(*) from public.reservas r where r.aula_id = a.id and r.opcao = op->>'nome')) order by ord)
                  from jsonb_array_elements(a.opcoes) with ordinality as t(op, ord)) as opcoes,
               public._direito_aula(me.email, a.tipo_exigido, (a.inicio at time zone 'America/Sao_Paulo')::date) as direito
          from public.aulas a
         where a.ativa and a.inicio + make_interval(mins => a.duracao_min) > now() - interval '12 hours'
      ) x where x.direito > 0 or json_array_length(x.inscritos) > 0
    ), '[]'::json)
  );
end $function$;

-- Reserva escolhendo a opção de cada pessoa: p_itens = [{"cadastro":"uuid","opcao":"Stand Up"}, ...]
create or replace function public.definir_inscritos_opcoes(p_token uuid, p_aula uuid, p_itens jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare me public.cadastros; a public.aulas; v_ids uuid[]; it jsonb; op jsonb; v_n int;
begin
  me := public._sessao(p_token);
  select * into a from public.aulas where id = p_aula;
  if a.id is null then raise exception 'AULA_NAO_ENCONTRADA'; end if;
  select coalesce(array_agg((x->>'cadastro')::uuid), '{}') into v_ids from jsonb_array_elements(coalesce(p_itens, '[]'::jsonb)) x;
  if a.opcoes is not null then
    for it in select * from jsonb_array_elements(coalesce(p_itens, '[]'::jsonb)) loop
      if not exists (select 1 from jsonb_array_elements(a.opcoes) o where o->>'nome' = it->>'opcao') then raise exception 'ESCOLHA_OPCAO'; end if;
    end loop;
  end if;
  perform set_config('mard.via_opcoes', '1', true);
  perform public.definir_inscritos(p_token, p_aula, v_ids);
  perform set_config('mard.via_opcoes', '', true);
  if a.opcoes is not null then
    update public.reservas r set opcao = x->>'opcao'
      from jsonb_array_elements(p_itens) x
     where r.aula_id = a.id and r.email = me.email and r.cadastro_id = (x->>'cadastro')::uuid;
    for op in select * from jsonb_array_elements(a.opcoes) loop
      select count(*) into v_n from public.reservas where aula_id = a.id and opcao = op->>'nome';
      if v_n > (op->>'vagas')::int then
        raise exception 'OPCAO_LOTADA|%|%', op->>'nome', greatest(0, (op->>'vagas')::int - (select count(*) from public.reservas where aula_id = a.id and opcao = op->>'nome' and email <> me.email));
      end if;
    end loop;
  end if;
end $$;
revoke all on function public.definir_inscritos_opcoes(uuid, uuid, jsonb) from public;
grant execute on function public.definir_inscritos_opcoes(uuid, uuid, jsonb) to anon, authenticated;

-- painel: a view precisa ser recriada para incluir a coluna nova
drop view if exists public.aulas_resumo;
create view public.aulas_resumo with (security_invoker = true) as
  select a.*, coalesce((select sum(r.lugares) from public.reservas r where r.aula_id = a.id), 0)::int as ocupadas
  from public.aulas a;
revoke all on public.aulas_resumo from anon;
grant select on public.aulas_resumo to authenticated;

-- Passeio de Caiaque e Stand Up: 5 pranchas + 13 lugares de caiaque
update public.aulas set opcoes = '[{"nome":"Stand Up","vagas":5},{"nome":"Caiaque duplo","vagas":10},{"nome":"Caiaque individual","vagas":3}]'::jsonb, vagas = 18
 where atividade = 'Passeio de Caiaque e Stand Up';
