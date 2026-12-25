-- MAR'D PARATY — Wellness só para Passaporte e Mini pacote. Ingresso de festa (avulso ou pacote diário) não libera aulas.
-- Atividades pagas (Escuna, Wakeboard, Caiaque e Stand Up) continuam valendo só para o que foi comprado.
-- Não apaga reservas nem ingressos: a consulta no final mostra o que precisa ser conferido.
create or replace function public._direito_aula(p_email text, p_tipo_exigido text, p_dia date) returns int
language sql stable security definer set search_path = public as $$
  select coalesce(sum(i.qtd), 0)::int
    from public.ingressos i join public.tipos_ingresso t on t.tipo = i.tipo
   where i.email = p_email and p_dia between t.acesso_inicio and t.acesso_fim
     and case when p_tipo_exigido is not null then coalesce(t.atividade, t.tipo) = p_tipo_exigido
              else t.tipo in ('Passaporte', 'Mini pacote') end;
$$;
revoke all on function public._direito_aula(text, text, date) from public, anon, authenticated;

-- conferência: como cada nome vendido na Ingresse é classificado, e reservas de quem ficou sem direito
with i as (
  select upper(coalesce(case x->>'product_type' when 'bundle' then x->>'bundle_name' when 'product' then x->>'product_name' else x->>'ticket_name' end, '')) nome,
         upper(coalesce(x->>'group_name', '')) g
    from public.ingresse_pedidos p, jsonb_array_elements(p.dados->'items') x
   where p.dados->>'order_status' in ('COMPLETED', 'PARTIALLY_CANCELLED'))
select secao, item, resultado, quantidade from (
  select '1. produto vendido' secao, nome item,
         case when public.ingresse_tipo(nome, g) in ('Passaporte', 'Mini pacote') then 'LIBERA wellness (' || public.ingresse_tipo(nome, g) || ')'
              when public.ingresse_tipo(nome, g) like any (array['Escuna', 'Wakeboard%', 'Caiaque%']) then 'só ' || public.ingresse_tipo(nome, g)
              else 'não libera' end resultado, count(*) quantidade
    from i group by 1, 2, 3
  union all
  select '2. reserva sem direito (nada foi apagado)', a.atividade || ' ' || to_char(a.inicio at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI'), r.email, count(*)
    from public.reservas r join public.aulas a on a.id = r.aula_id
   where a.tipo_exigido is null and public._direito_aula(r.email, null, (a.inicio at time zone 'America/Sao_Paulo')::date) = 0
   group by 1, 2, 3) z
order by 1, 3, 2;
