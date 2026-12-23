-- MAR'D PARATY — Carteira com os ingressos das atividades exclusivas, e essas atividades aparecem para todos
-- (quem não tem o ingresso vê a grade e o convite para comprar; a reserva continua bloqueada no servidor).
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
                                 where r.email = me.email and a.tipo_exigido = i.tipo)) order by i.tipo)
                    from public.ingressos i join public.tipos_ingresso ti on ti.tipo = i.tipo
                   where i.email = me.email and ti.exclusivo and i.qtd > 0), '[]'::json),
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
