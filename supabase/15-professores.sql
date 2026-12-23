-- MAR'D PARATY — Acesso dos professores: link individual com a grade, o local e quantos inscritos tem cada aula.
create table if not exists public.professor_acesso (
  codigo text primary key default lower(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10)),
  nome text not null unique,          -- igual ao campo "instrutor" das aulas
  ve_tudo boolean not null default false,  -- supervisão: vê a grade inteira
  ativo boolean not null default true);
alter table public.professor_acesso enable row level security;
drop policy if exists prof_admin on public.professor_acesso;
create policy prof_admin on public.professor_acesso for all to authenticated using (public.is_admin()) with check (public.is_admin());

insert into public.professor_acesso (nome) select distinct instrutor from public.aulas where instrutor is not null and instrutor <> '' on conflict (nome) do nothing;
insert into public.professor_acesso (nome, ve_tudo) values ('Equipe Mar''D (todas as aulas)', true) on conflict (nome) do nothing;

create or replace function public.professor_grade(p_codigo text) returns json
language plpgsql security definer set search_path = public as $$
declare p public.professor_acesso;
begin
  select * into p from public.professor_acesso where codigo = lower(trim(p_codigo)) and ativo;
  if p.codigo is null then perform pg_sleep(0.8); raise exception 'CODIGO_INVALIDO'; end if;
  return json_build_object('nome', p.nome, 've_tudo', p.ve_tudo, 'agora', now(),
    'aulas', coalesce((select json_agg(json_build_object(
        'id', a.id, 'atividade', a.atividade, 'categoria', a.categoria, 'inicio', a.inicio, 'duracao_min', a.duracao_min,
        'local', a.local, 'instrutor', a.instrutor, 'observacao', a.observacao, 'vagas', a.vagas,
        'inscritos', (select count(*) from public.reservas r where r.aula_id = a.id),
        'opcoes', (select json_agg(json_build_object('nome', op->>'nome', 'vagas', (op->>'vagas')::int,
                     'inscritos', (select count(*) from public.reservas r where r.aula_id = a.id and r.opcao = op->>'nome')) order by ord)
                   from jsonb_array_elements(a.opcoes) with ordinality t(op, ord)))
        order by a.inicio, a.atividade)
      from public.aulas a
     where a.ativa and (p.ve_tudo or a.instrutor = p.nome)
       and a.inicio + make_interval(mins => a.duracao_min) > now() - interval '12 hours'), '[]'::json));
end $$;
revoke all on function public.professor_grade(text) from public;
grant execute on function public.professor_grade(text) to anon, authenticated;
