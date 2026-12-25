-- Painel dos professores: * em quem entrou pela lista de influenciadoras e não comprou ingresso.
create or replace function public.professor_nomes(p_codigo text, p_senha text) returns json
language plpgsql security definer set search_path = public as $$
declare p public.professor_acesso;
begin
  select * into p from public.professor_acesso where codigo = lower(trim(p_codigo)) and ativo;
  if p.codigo is null or not exists (select 1 from public.professor_senha where senha = upper(trim(p_senha)))
    then perform pg_sleep(1); raise exception 'SENHA_INVALIDA'; end if;
  return coalesce((select json_object_agg(t.aula_id, t.quem) from (
      select r.aula_id, json_agg(json_build_object(
               'nome', case when k.nome ~* '^ingresso \d+$' then null else k.nome end,
               'instagram', case when k.publico then nullif(k.instagram, '') end,
               'opcao', r.opcao,
               'influ', exists (select 1 from public.ingressos i where i.email = r.email and i.tipo = 'Influenciadoras Paraty' and i.qtd > 0)
                 and not exists (select 1 from public.ingressos i where i.email = r.email and i.qtd > 0
                   and (i.tipo in ('Passaporte', 'Mini pacote') or i.tipo like 'Avulso %'))) order by k.nome) quem
        from public.reservas r join public.cadastros k on k.id = r.cadastro_id join public.aulas a on a.id = r.aula_id
       where a.ativa and (p.ve_tudo or a.instrutor = p.nome)
         and a.inicio + make_interval(mins => a.duracao_min) > now() - interval '12 hours'
       group by r.aula_id) t), '{}'::json);
end $$;
