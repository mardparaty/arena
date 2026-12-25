-- Grupo "Influenciadoras Paraty": agenda os esportes e wellness de 26/12 a 02/01, 1 lugar por aula.
insert into public.tipos_ingresso (tipo, acesso_inicio, acesso_fim)
values ('Influenciadoras Paraty', '2026-12-26', '2027-01-02') on conflict (tipo) do nothing;

create or replace function public._direito_aula(p_email text, p_tipo_exigido text, p_dia date) returns int
language sql stable security definer set search_path = public as $$
  select case when p_tipo_exigido is not null then coalesce(sum(i.qtd), 0)
    else greatest(
      coalesce(sum(i.qtd) filter (where t.tipo in ('Passaporte', 'Mini pacote') or t.tipo like 'Avulso %'), 0),
      least(1, coalesce(sum(i.qtd) filter (where t.tipo = 'Influenciadoras Paraty'), 0)))
    end::int
    from public.ingressos i join public.tipos_ingresso t on t.tipo = i.tipo
   where i.email = p_email and p_dia between t.acesso_inicio and t.acesso_fim
     and (p_tipo_exigido is null or coalesce(t.atividade, t.tipo) = p_tipo_exigido);
$$;
revoke all on function public._direito_aula(text, text, date) from public, anon, authenticated;

-- Os e-mails do grupo NÃO ficam no repositório (ele é público).
