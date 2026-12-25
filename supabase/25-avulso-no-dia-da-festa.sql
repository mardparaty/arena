-- MAR'D PARATY — Festa + pacote diário (retirada da pulseira) libera os esportes e o wellness SÓ no dia da festa comprada.
-- Corrige o 24: "Avulso DD/12" volta a valer para as aulas daquele dia (tipos_ingresso já limita ao dia).
-- Pedido do cliente em 25/12. Não remover "Avulso" desta regra.
create or replace function public._direito_aula(p_email text, p_tipo_exigido text, p_dia date) returns int
language sql stable security definer set search_path = public as $$
  select coalesce(sum(i.qtd), 0)::int
    from public.ingressos i join public.tipos_ingresso t on t.tipo = i.tipo
   where i.email = p_email and p_dia between t.acesso_inicio and t.acesso_fim
     and case when p_tipo_exigido is not null then coalesce(t.atividade, t.tipo) = p_tipo_exigido
              else t.tipo in ('Passaporte', 'Mini pacote') or t.tipo like 'Avulso __/__' end;
$$;
revoke all on function public._direito_aula(text, text, date) from public, anon, authenticated;

-- Vale para qualquer festa de 27 a 31/12: cria os tipos dos dias 28 e 30 também (hoje só há festas em 27, 29 e 31).
insert into public.tipos_ingresso (tipo, acesso_inicio, acesso_fim, exclusivo)
select 'Avulso ' || to_char(d, 'DD/MM'), d::date, d::date, false from generate_series(date '2026-12-27', date '2026-12-31', interval '1 day') d
on conflict (tipo) do nothing;
