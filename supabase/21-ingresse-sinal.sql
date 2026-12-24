-- MAR'D PARATY — Atualização mais rápida e segura com a Ingresse.
-- 1) Todo aviso autêntico do webhook dispara a leitura da API na hora (sem esperar os 30 segundos).
create or replace function public.ingresse_sinal() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.headers->>'assinatura' = 'ok' then perform ingresse_api_chamar(); end if;
  return null;
exception when others then return null; -- o aviso fica guardado mesmo se a chamada falhar
end $$;
revoke all on function public.ingresse_sinal() from public, anon, authenticated;
drop trigger if exists ingresse_sinal on public.webhook_ingresse;
create trigger ingresse_sinal after insert on public.webhook_ingresse for each row execute function public.ingresse_sinal();

-- 2) A cada hora relê todos os pedidos, para nada escapar.
select cron.schedule('ingresse-releitura', '7 * * * *', 'update public.ingresse_api_estado set desde = null where id = 1');

-- 3) Limpa o histórico das execuções automáticas, para o banco não crescer à toa.
select cron.schedule('ingresse-limpeza', '23 5 * * *', $$delete from cron.job_run_details where end_time < now() - interval '2 days'$$);
