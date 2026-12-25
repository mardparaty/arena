-- MAR'D PARATY — Painel dos professores mostra quem reservou, só para quem tem o código da equipe.
-- O código é sorteado aqui e fica apenas no banco (não vai para o GitHub). Para trocar: delete from public.professor_senha; e rode de novo.
create table if not exists public.professor_senha (id int primary key default 1 check (id = 1), senha text not null);
alter table public.professor_senha enable row level security;
revoke all on public.professor_senha from anon, authenticated;
insert into public.professor_senha (id, senha) values (1, upper(substr(md5(gen_random_uuid()::text), 1, 6))) on conflict (id) do nothing;

-- Só nome e, para quem escolheu aparecer na turma, o Instagram. E-mail e telefone nunca saem.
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
               'opcao', r.opcao) order by k.nome) quem
        from public.reservas r join public.cadastros k on k.id = r.cadastro_id join public.aulas a on a.id = r.aula_id
       where a.ativa and (p.ve_tudo or a.instrutor = p.nome)
         and a.inicio + make_interval(mins => a.duracao_min) > now() - interval '12 hours'
       group by r.aula_id) t), '{}'::json);
end $$;
revoke all on function public.professor_nomes(text, text) from public;
grant execute on function public.professor_nomes(text, text) to anon, authenticated;

select senha as codigo_dos_professores from public.professor_senha;
