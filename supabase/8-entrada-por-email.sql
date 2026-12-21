-- MAR'D PARATY — Entrada só com o e-mail da compra (sem cadastro).
-- Cada ingresso com direito às atividades vira um participante "Ingresso 1", "Ingresso 2"…
create or replace function public.cliente_entrar_email(p_email text) returns json
language plpgsql security definer set search_path = public as $$
declare v_email text := lower(trim(p_email)); v_lim int := 0; v_qtd int; v_id uuid; k int;
begin
  perform 1 from public.habilitados where email = v_email and ativo for update;
  if found then v_lim := public._limite_cadastros(v_email); end if;
  if v_lim = 0 then perform pg_sleep(0.6); raise exception 'NAO_HABILITADO'; end if;
  select count(*) into v_qtd from public.cadastros where email = v_email;
  for k in v_qtd + 1 .. v_lim loop
    insert into public.cadastros (email, nome, telefone) values (v_email, 'Ingresso ' || k, '');
  end loop;
  select id into v_id from public.cadastros where email = v_email order by criado_em, nome limit 1;
  return json_build_object('token', public._nova_sessao(v_id, v_email));
end $$;
revoke all on function public.cliente_entrar_email(text) from public;
grant execute on function public.cliente_entrar_email(text) to anon, authenticated;
