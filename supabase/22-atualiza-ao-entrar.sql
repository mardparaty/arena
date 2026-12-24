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
