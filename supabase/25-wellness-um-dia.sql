-- MAR'D PARATY — Quem comprou o wellness de um dia só (Avulso DD/12) volta a agendar, apenas naquele dia.
-- Vale para Passaporte, Mini pacote e Avulso. Festa sem wellness continua sem acesso.
create or replace function public._direito_aula(p_email text, p_tipo_exigido text, p_dia date) returns int
language sql stable security definer set search_path = public as $$
  select coalesce(sum(i.qtd), 0)::int
    from public.ingressos i join public.tipos_ingresso t on t.tipo = i.tipo
   where i.email = p_email and p_dia between t.acesso_inicio and t.acesso_fim
     and case when p_tipo_exigido is not null then coalesce(t.atividade, t.tipo) = p_tipo_exigido
              else t.tipo in ('Passaporte', 'Mini pacote') or t.tipo like 'Avulso %' end;
$$;
revoke all on function public._direito_aula(text, text, date) from public, anon, authenticated;

-- conferência: quantas pessoas têm wellness de um dia só, por dia
select i.tipo, count(distinct i.email) as pessoas, sum(i.qtd) as ingressos, t.acesso_inicio as vale_em
  from public.ingressos i join public.tipos_ingresso t on t.tipo = i.tipo
 where i.tipo like 'Avulso %' and i.qtd > 0
 group by i.tipo, t.acesso_inicio order by 1;
