-- Cole tudo no SQL Editor do Supabase e toque em Run. É a junção dos arquivos 22 e 23.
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

-- TURMA DE CADA AULA — nome, foto e Instagram de quem escolheu aparecer.
-- Só aparece quem preencheu e tocou em "Salvar e aparecer na turma"; só quem está logado no app (tem ingresso) consegue ver. E-mail e telefone nunca saem daqui.
alter table public.cadastros add column if not exists instagram text not null default '';
alter table public.cadastros add column if not exists publico boolean not null default false;
alter table public.cadastros add column if not exists foto text;   -- miniatura JPEG (até 40 mil caracteres)

create or replace function public.cliente_turmas(p_token uuid) returns json
language plpgsql security definer set search_path = public as $$
declare me public.cadastros;
begin
  me := public._sessao(p_token);
  return json_build_object(
    'meus', coalesce((select json_object_agg(k.id, json_build_object('nome', k.nome, 'instagram', k.instagram, 'publico', k.publico, 'foto', k.foto)) from cadastros k where k.email = me.email), '{}'::json),
    'turmas', coalesce((select json_object_agg(t.aula_id, t.quem) from (
        select r.aula_id, json_agg(json_build_object('id', k.id, 'nome', k.nome, 'instagram', k.instagram, 'fv', left(md5(k.foto), 8)) order by r.criada_em) quem
          from reservas r join cadastros k on k.id = r.cadastro_id join aulas a on a.id = r.aula_id
         where k.publico and a.ativa group by r.aula_id) t), '{}'::json));
end $$;

-- as fotos vêm à parte (e ficam guardadas no celular), para o app não baixar todas a cada atualização
create or replace function public.cliente_fotos(p_token uuid, p_ids uuid[]) returns json
language plpgsql security definer set search_path = public as $$
begin
  perform public._sessao(p_token);
  return coalesce((select json_object_agg(id, foto) from (select id, foto from cadastros where id = any(p_ids[1:60]) and publico and foto is not null) x), '{}'::json);
end $$;

drop function if exists public.cliente_perfil(uuid, uuid, text, text, boolean);
-- p_foto: null mantém a foto atual, '' apaga, ou a miniatura nova. Quem sai da turma tem a foto apagada.
create or replace function public.cliente_perfil(p_token uuid, p_cadastro uuid, p_nome text, p_instagram text, p_publico boolean, p_foto text default null) returns void
language plpgsql security definer set search_path = public as $$
declare me public.cadastros; v_nome text := regexp_replace(trim(coalesce(p_nome, '')), '\s+', ' ', 'g');
  v_ig text := lower(regexp_replace(regexp_replace(trim(coalesce(p_instagram, '')), '^(https?://)?(www\.)?instagram\.com/', '', 'i'), '^@|[/?].*$', '', 'g'));
begin
  me := public._sessao(p_token);
  if not exists (select 1 from cadastros where id = p_cadastro and email = me.email) then raise exception 'PESSOA_INVALIDA'; end if;
  if not coalesce(p_publico, false) then update cadastros set publico = false, foto = null where id = p_cadastro; return; end if;
  if length(v_nome) not between 2 and 60 or v_nome ~* '^ingresso \d+$' or v_nome ~ '[<>@/]' then raise exception 'NOME_PERFIL'; end if;
  if v_ig <> '' and v_ig !~ '^[a-z0-9._]{1,30}$' then raise exception 'INSTAGRAM_INVALIDO'; end if;
  if coalesce(p_foto, '') <> '' and (length(p_foto) > 40000 or p_foto !~ '^data:image/jpeg;base64,[A-Za-z0-9+/]+=*$') then raise exception 'FOTO_INVALIDA'; end if;
  update cadastros set nome = v_nome, instagram = v_ig, publico = true,
    foto = case when p_foto is null then foto else nullif(p_foto, '') end where id = p_cadastro;
end $$;
revoke all on function public.cliente_turmas(uuid), public.cliente_fotos(uuid, uuid[]), public.cliente_perfil(uuid, uuid, text, text, boolean, text) from public;
grant execute on function public.cliente_turmas(uuid), public.cliente_fotos(uuid, uuid[]), public.cliente_perfil(uuid, uuid, text, text, boolean, text) to anon, authenticated;
-- MAR'D PARATY — Roda de Capoeira (25 vagas) e novo Termo (saúde, riscos, menores). Pode rodar mais de uma vez.
insert into public.aulas (atividade, categoria, inicio, duracao_min, vagas, local, ativa)
select 'Roda de Capoeira', 'Experiências', d::timestamptz, 60, 25, 'Areia (local a confirmar)', true
  from (values ('2026-12-28T16:00:00-03:00'), ('2026-12-30T16:00:00-03:00')) v(d)
 where not exists (select 1 from public.aulas a where a.atividade = 'Roda de Capoeira' and a.inicio = d::timestamptz);

-- termo novo: todo mundo precisa ler e aceitar de novo antes da próxima reserva
update public.config set termos_versao = 2 where id = 1 and termos_versao < 2;

select atividade, to_char(inicio at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI') as quando, vagas from public.aulas where atividade = 'Roda de Capoeira' order by inicio;
