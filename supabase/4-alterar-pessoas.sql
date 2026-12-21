-- Alterar a quantidade de pessoas de uma reserva já feita (incluir ou tirar pessoas)
create or replace function public.alterar_lugares(p_token uuid, p_aula uuid, p_lugares int) returns void
language plpgsql security definer set search_path = public as $$
declare v_email text; a public.aulas; c public.config; v_atual int; v_ocup int; v_dir int; v_usados int; v_conf text;
begin
  v_email := public._email_da_sessao(p_token);
  if p_lugares is null or p_lugares < 1 then raise exception 'LUGARES_INVALIDOS'; end if;
  select * into c from public.config where id = 1;
  select * into a from public.aulas where id = p_aula for update;
  if a.id is null then raise exception 'AULA_NAO_ENCONTRADA'; end if;
  select lugares into v_atual from public.reservas where aula_id = a.id and email = v_email;
  if v_atual is null then raise exception 'RESERVA_NAO_ENCONTRADA'; end if;
  if p_lugares = v_atual then return; end if;
  if p_lugares < v_atual then
    if now() > a.inicio - make_interval(mins => c.cancelar_ate_min) then raise exception 'CANCELAMENTO_ENCERRADO'; end if;
  else
    if not a.ativa then raise exception 'AULA_NAO_ENCONTRADA'; end if;
    if now() > a.inicio - make_interval(mins => c.reservar_ate_min) then raise exception 'RESERVAS_ENCERRADAS'; end if;
    v_dir := public._direito(v_email, (a.inicio at time zone 'America/Sao_Paulo')::date);
    if p_lugares > v_dir then raise exception 'ACIMA_DO_DIREITO'; end if;
    select coalesce(sum(r.lugares), 0),
           string_agg(o.atividade || ' às ' || to_char(o.inicio at time zone 'America/Sao_Paulo', 'HH24:MI')
                      || case when r.lugares > 1 then ' (' || r.lugares || ' pessoas)' else '' end, ', ')
      into v_usados, v_conf
      from public.reservas r join public.aulas o on o.id = r.aula_id
     where r.email = v_email and o.id <> a.id
       and o.inicio < a.inicio + make_interval(mins => a.duracao_min)
       and a.inicio < o.inicio + make_interval(mins => o.duracao_min);
    if v_usados + p_lugares > v_dir then
      raise exception 'CONFLITO_HORARIO|%|%', v_conf, greatest(v_dir - v_usados - v_atual, 0);
    end if;
    select coalesce(sum(lugares), 0) into v_ocup from public.reservas where aula_id = a.id;
    if v_ocup - v_atual + p_lugares > a.vagas then raise exception 'VAGAS_INSUFICIENTES|%', greatest(a.vagas - v_ocup, 0); end if;
  end if;
  update public.reservas set lugares = p_lugares where aula_id = a.id and email = v_email;
end $$;
revoke all on function public.alterar_lugares(uuid, uuid, int) from public;
grant execute on function public.alterar_lugares(uuid, uuid, int) to anon, authenticated;
