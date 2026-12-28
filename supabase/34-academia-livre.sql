-- Academia Livre (pedido do cliente em 28/12): 10h às 12h e 14h às 16h, turmas de 40 min com 20 vagas, de 28 a 30/12.
-- Substitui o 33. Turma antiga que já tenha reserva não é apagada. Pode rodar mais de uma vez.
begin;
update public.aulas set atividade = 'Academia Livre', duracao_min = 40, vagas = 20, ativa = true
 where atividade = 'Academia' and inicio >= '2026-12-28T00:00:00-03:00';

delete from public.aulas a
 where a.atividade = 'Academia Livre' and a.inicio >= '2026-12-28T00:00:00-03:00' and a.inicio < '2026-12-31T00:00:00-03:00'
   and (a.inicio at time zone 'America/Sao_Paulo')::time not in ('10:00', '10:40', '11:20', '14:00', '14:40', '15:20')
   and not exists (select 1 from public.reservas r where r.aula_id = a.id);

insert into public.aulas (atividade, categoria, inicio, duracao_min, vagas, local, ativa)
select 'Academia Livre', 'Treinos', (d + h) at time zone 'America/Sao_Paulo', 40, 20, 'Beach Club', true
  from unnest(array['2026-12-28', '2026-12-29', '2026-12-30']::date[]) d,
       unnest(array['10:00', '10:40', '11:20', '14:00', '14:40', '15:20']::time[]) h
 where not exists (select 1 from public.aulas a
                    where a.atividade = 'Academia Livre' and a.inicio = (d + h) at time zone 'America/Sao_Paulo');
commit;

select to_char(a.inicio at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI') as quando, a.atividade, a.vagas,
       (select count(*) from public.reservas r where r.aula_id = a.id) as reservas
  from public.aulas a where a.atividade = 'Academia Livre' order by a.inicio;
