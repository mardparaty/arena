-- MAR'D PARATY — Quem clica em "Entrar" pede uma leitura da Ingresse na hora.
-- Não cadastra o e-mail digitado: só entra quem tem ingresso na Ingresse. No máximo uma leitura a cada 10 segundos, para todos os clientes juntos.
alter table public.ingresse_api_estado add column if not exists pedido_em timestamptz;

create or replace function public.acesso_atualizar(p_disparar boolean default true) returns json
language plpgsql security definer set search_path = public as $$
begin
  if p_disparar then
    update ingresse_api_estado set pedido_em = clock_timestamp() where id = 1 and (pedido_em is null or pedido_em < clock_timestamp() - interval '10 seconds');
    if found then perform ingresse_api_chamar(); end if;
  end if;
  -- pronto = já terminou uma leitura feita depois do último pedido
  return (select json_build_object('pronto', coalesce(ultimo_ok > pedido_em, false)) from ingresse_api_estado where id = 1);
end $$;
revoke all on function public.acesso_atualizar(boolean) from public;
grant execute on function public.acesso_atualizar(boolean) to anon, authenticated;

-- TURMA DE CADA AULA — nome e Instagram de quem escolheu aparecer.
-- Só aparece quem preencheu e tocou em "Aparecer na turma"; só quem está logado no app (tem ingresso) consegue ver. E-mail e telefone nunca saem daqui.
alter table public.cadastros add column if not exists instagram text not null default '';
alter table public.cadastros add column if not exists publico boolean not null default false;

create or replace function public.cliente_turmas(p_token uuid) returns json
language plpgsql security definer set search_path = public as $$
declare me public.cadastros;
begin
  me := public._sessao(p_token);
  return json_build_object(
    'meus', coalesce((select json_object_agg(k.id, json_build_object('nome', k.nome, 'instagram', k.instagram, 'publico', k.publico)) from cadastros k where k.email = me.email), '{}'::json),
    'turmas', coalesce((select json_object_agg(t.aula_id, t.quem) from (
        select r.aula_id, json_agg(json_build_object('nome', k.nome, 'instagram', k.instagram) order by r.criada_em) quem
          from reservas r join cadastros k on k.id = r.cadastro_id join aulas a on a.id = r.aula_id
         where k.publico and a.ativa group by r.aula_id) t), '{}'::json));
end $$;

create or replace function public.cliente_perfil(p_token uuid, p_cadastro uuid, p_nome text, p_instagram text, p_publico boolean) returns void
language plpgsql security definer set search_path = public as $$
declare me public.cadastros; v_nome text := regexp_replace(trim(coalesce(p_nome, '')), '\s+', ' ', 'g');
  v_ig text := lower(regexp_replace(regexp_replace(trim(coalesce(p_instagram, '')), '^(https?://)?(www\.)?instagram\.com/', '', 'i'), '^@|[/?].*$', '', 'g'));
begin
  me := public._sessao(p_token);
  if not exists (select 1 from cadastros where id = p_cadastro and email = me.email) then raise exception 'PESSOA_INVALIDA'; end if;
  if not coalesce(p_publico, false) then update cadastros set publico = false where id = p_cadastro; return; end if;
  if length(v_nome) not between 2 and 60 or v_nome ~* '^ingresso \d+$' or v_nome ~ '[<>@/]' then raise exception 'NOME_PERFIL'; end if;
  if v_ig <> '' and v_ig !~ '^[a-z0-9._]{1,30}$' then raise exception 'INSTAGRAM_INVALIDO'; end if;
  update cadastros set nome = v_nome, instagram = v_ig, publico = true where id = p_cadastro;
end $$;
revoke all on function public.cliente_turmas(uuid), public.cliente_perfil(uuid, uuid, text, text, boolean) from public;
grant execute on function public.cliente_turmas(uuid), public.cliente_perfil(uuid, uuid, text, text, boolean) to anon, authenticated;
