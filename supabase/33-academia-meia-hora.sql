-- Academia (pedido do cliente em 28/12): sem influenciador, 10h às 12h e 14h às 16h, turmas de 30 min com 15 vagas, de 28 a 30/12.
-- Pode rodar mais de uma vez: não duplica turmas.
begin;
update public.aulas
   set atividade = 'Academia', duracao_min = 30, vagas = 15, instrutor = null, observacao = null, ativa = true
 where atividade = 'Academia com influenciador' and inicio >= '2026-12-28T00:00:00-03:00';

insert into public.aulas (atividade, categoria, inicio, duracao_min, vagas, local, ativa)
select 'Academia', 'Treinos', (d + h) at time zone 'America/Sao_Paulo', 30, 15, 'Beach Club', true
  from unnest(array['2026-12-28', '2026-12-29', '2026-12-30']::date[]) d,
       unnest(array['10:00', '10:30', '11:00', '11:30', '14:00', '14:30', '15:00', '15:30']::time[]) h
 where not exists (select 1 from public.aulas a
                    where a.atividade = 'Academia' and a.inicio = (d + h) at time zone 'America/Sao_Paulo');
commit;

select to_char(inicio at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI') as quando, atividade, duracao_min, vagas, ativa
  from public.aulas where atividade = 'Academia' order by inicio;
