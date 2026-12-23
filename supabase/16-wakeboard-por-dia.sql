-- MAR'D PARATY — Wakeboard: 1 ingresso = 1 reserva, somente no dia comprado (a Ingresse vende "WAKEBOARD 28/12").
-- Também corrige as demais atividades pagas: antes, a mesma pessoa podia repetir a atividade com um só ingresso.
begin;

alter table public.tipos_ingresso add column if not exists atividade text;  -- atividade que o ingresso libera, quando difere do nome do tipo
insert into public.tipos_ingresso (tipo, acesso_inicio, acesso_fim, exclusivo, atividade)
select 'Wakeboard ' || to_char(d, 'DD/MM'), d::date, d::date, true, 'Wakeboard' from generate_series(date '2026-12-27', date '2026-12-30', interval '1 day') d
on conflict (tipo) do nothing;

create or replace function public._direito_aula(p_email text, p_tipo_exigido text, p_dia date) returns int
language sql stable security definer set search_path = public as $$
  select coalesce(sum(i.qtd), 0)::int
    from public.ingressos i join public.tipos_ingresso t on t.tipo = i.tipo
   where i.email = p_email and p_dia between t.acesso_inicio and t.acesso_fim
     and case when p_tipo_exigido is not null then coalesce(t.atividade, t.tipo) = p_tipo_exigido else not t.exclusivo end;
$$;

CREATE OR REPLACE FUNCTION public.definir_inscritos(p_token uuid, p_aula uuid, p_cadastros uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare me public.cadastros; a public.aulas; c public.config; v_dia date; v_novos uuid[]; v_saem uuid[]; v_entram uuid[];
        v_dir int; v_usando int; v_ocup int; pk public.cadastros; v_conf text; v_n int; v_no_dia int; v_total int; v_ing int;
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
    if not exists (select 1 from public.termos_aceites t where t.email = me.email and t.versao = c.termos_versao) then raise exception 'TERMOS_PENDENTES'; end if;
    if a.opcoes is not null and coalesce(current_setting('mard.via_opcoes', true), '') <> '1' then raise exception 'ESCOLHA_OPCAO'; end if;
    if now() > a.inicio - make_interval(mins => c.reservar_ate_min) then raise exception 'RESERVAS_ENCERRADAS'; end if;
    v_dir := public._direito_aula(me.email, a.tipo_exigido, v_dia);
    if v_dir = 0 then raise exception 'SEM_DIREITO_DIA'; end if;
    if a.tipo_exigido is not null then
      -- atividade paga à parte: cada ingresso vale 1 reserva, no dia em que o ingresso é válido
      select count(*) filter (where (o.inicio at time zone 'America/Sao_Paulo')::date = v_dia), count(*) into v_no_dia, v_total
        from public.reservas r join public.aulas o on o.id = r.aula_id
       where r.email = me.email and o.id <> a.id and o.tipo_exigido = a.tipo_exigido;
      select coalesce(sum(i.qtd), 0) into v_ing from public.ingressos i join public.tipos_ingresso t on t.tipo = i.tipo
       where i.email = me.email and coalesce(t.atividade, t.tipo) = a.tipo_exigido;
      if v_no_dia + cardinality(v_novos) > v_dir or v_total + cardinality(v_novos) > v_ing then
        raise exception 'INGRESSO_USADO|%', a.tipo_exigido;
      end if;
    else
      -- pessoas diferentes do e-mail nesse dia não podem passar da quantidade de ingressos
      select count(*) into v_usando from (
        select r.cadastro_id from public.reservas r join public.aulas o on o.id = r.aula_id
         where r.email = me.email and o.id <> a.id
           and o.tipo_exigido is null and (o.inicio at time zone 'America/Sao_Paulo')::date = v_dia
        union select unnest(v_novos)) p;
      if v_usando > v_dir then raise exception 'ACIMA_DO_DIREITO|%', v_dir; end if;
    end if;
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
    'exclusivos', coalesce((select json_agg(json_build_object('tipo', i.tipo, 'qtd', i.qtd,
                     'usados', (select count(*) from public.reservas r join public.aulas a on a.id = r.aula_id
                                 where r.email = me.email and a.tipo_exigido = coalesce(ti.atividade, ti.tipo)
                                   and (a.inicio at time zone 'America/Sao_Paulo')::date between ti.acesso_inicio and ti.acesso_fim)) order by i.tipo)
                    from public.ingressos i join public.tipos_ingresso ti on ti.tipo = i.tipo
                   where i.email = me.email and ti.exclusivo and i.qtd > 0), '[]'::json),
    'termos_versao', c.termos_versao,
    'termos_ok', exists (select 1 from public.termos_aceites t where t.email = me.email and t.versao = c.termos_versao),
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
      ) x where x.direito > 0 or x.tipo_exigido is not null or json_array_length(x.inscritos) > 0
    ), '[]'::json)
  );
end $function$;

create or replace function public.importar_mailing(p_token text, p_rows jsonb) returns json
language plpgsql security definer set search_path = public as $$
declare v_ins int := 0; v_upd int := 0; v_del int := 0; v_linhas int; v_novo_total int; v_atual_total int;
begin
  if p_token is distinct from (select token from public.sync_config where id = 1) then
    perform pg_sleep(1); raise exception 'TOKEN_INVALIDO';
  end if;
  v_linhas := jsonb_array_length(coalesce(p_rows, '[]'::jsonb));

  create temp table _m on commit drop as
  select coalesce(x->>'tx', '') tx, upper(coalesce(x->>'grupo', '')) g, upper(coalesce(x->>'tipo', '')) t,
         coalesce(nullif(regexp_replace(coalesce(x->>'qtd', ''), '\D', '', 'g'), ''), '0')::int q,
         lower(trim(coalesce(x->>'email', ''))) email, trim(coalesce(x->>'nome', '')) nome
    from jsonb_array_elements(coalesce(p_rows, '[]'::jsonb)) x;
  delete from _m where email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or q <= 0;

  create temp table _c on commit drop as
  select *, case
      when t || g like '%WAKE%' then 'Wakeboard' || coalesce(' ' || coalesce(substring(t from '(27|28|29|30)/12'), substring(g from '(27|28|29|30)/12')) || '/12', '')
      when t || g like '%CAIAQUE%' or t || g like '%STAND UP%' or t || g like '%PADDLE%' then 'Caiaque e Stand Up'
      when t like '%PASSAPORTE%' then 'Passaporte'
      when t like '%MINI PACOTE%' then 'Mini pacote'
      when t || g like '%ESCUNA%' then 'Escuna'
      when t like '%RETIRADA%' then '_ret'
      when t like '%PACOTE DI%' then '_pac'
      when g ~ '\d\d/12' then '_festa'
      else '_outro' end as k,
    substring(g from '(\d\d)/12') as dia
  from _m;

  create temp table _n (email text, tipo text, qtd int) on commit drop;
  insert into _n select email, k, sum(q) from _c where k not like '\_%' group by email, k;

  -- festa avulsa + retirada de pulseira no mesmo pedido: libera o dia da festa
  insert into _n
  select email, 'Avulso ' || dia || '/12', sum(lib) from (
    select f.tx, f.email, f.dia,
           greatest(0, least(f.fq, r.rq - coalesce(sum(f.fq) over (partition by f.tx order by f.dia rows between unbounded preceding and 1 preceding), 0))) lib
      from (select tx, max(email) email, dia, sum(q) fq from _c where k = '_festa' group by tx, dia) f
      join (select tx, sum(q) rq from _c where k = '_ret' group by tx) r using (tx)
  ) a where lib > 0 group by email, dia;

  -- pacote diário: libera o dia da festa que a pessoa tem no mesmo e-mail
  insert into _n
  select p.email, 'Avulso ' || f.dia || '/12', least(p.pq, f.fq)
    from (select email, sum(q) pq from _c where k = '_pac' group by email) p
    join (select email, dia, sum(q) fq from _c where k = '_festa' group by email, dia) f using (email);

  create temp table _f on commit drop as
  select n.email, n.tipo, sum(n.qtd)::int qtd from _n n
   where exists (select 1 from public.tipos_ingresso ti where ti.tipo = n.tipo)
     and not exists (select 1 from public.ingressos i where i.email = n.email and i.origem = 'manual')
   group by n.email, n.tipo
  having sum(n.qtd) > 0;

  -- trava de segurança: não aplica uma leitura muito menor que a base atual
  select coalesce(sum(qtd), 0) into v_novo_total from _f where tipo in ('Passaporte', 'Mini pacote');
  select coalesce(sum(qtd), 0) into v_atual_total from public.ingressos where origem = 'mailing' and tipo in ('Passaporte', 'Mini pacote');
  if v_novo_total < v_atual_total * 0.8 then
    insert into public.sync_log (linhas, erro) values (v_linhas, format('IMPORT_SUSPEITO: %s ingressos lidos, %s na base', v_novo_total, v_atual_total));
    return json_build_object('ok', false, 'erro', 'IMPORT_SUSPEITO', 'lidos', v_novo_total, 'base', v_atual_total);
  end if;

  insert into public.habilitados (email, nome)
  select distinct on (c.email) c.email, nullif(c.nome, '') from _c c where c.email in (select email from _f)
  on conflict (email) do update set ativo = true;

  select count(*) into v_ins from _f f where not exists (select 1 from public.ingressos i where i.email = f.email and i.tipo = f.tipo);
  select count(*) into v_upd from _f f join public.ingressos i using (email, tipo) where i.qtd <> f.qtd;
  insert into public.ingressos (email, tipo, qtd, origem) select email, tipo, qtd, 'mailing' from _f
  on conflict (email, tipo) do update set qtd = excluded.qtd, origem = 'mailing';

  delete from public.ingressos i where i.origem = 'mailing'
     and not exists (select 1 from _f f where f.email = i.email and f.tipo = i.tipo);
  get diagnostics v_del = row_count;

  insert into public.sync_log (linhas, incluidos, alterados, removidos) values (v_linhas, v_ins, v_upd, v_del);
  delete from public.sync_log where em < now() - interval '30 days';
  return json_build_object('ok', true, 'linhas', v_linhas, 'incluidos', v_ins, 'alterados', v_upd, 'removidos', v_del);
end $$;

-- marketing@suttonsp.com.br fica sem acesso ao Wakeboard (conta manual)
update public.ingressos set qtd = 0 where email = 'marketing@suttonsp.com.br' and tipo = 'Wakeboard';

commit;
