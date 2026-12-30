-- 30/12: Caiaque e Stand Up só às 17h (horário que já tem reservas). Horário com reserva nunca é retirado. Pode rodar mais de uma vez.
update public.aulas a set ativa = false
 where a.ativa and a.atividade ilike '%caiaque%'
   and a.inicio >= '2026-12-30T00:00:00-03:00' and a.inicio < '2026-12-31T00:00:00-03:00'
   and a.inicio <> '2026-12-30T17:00:00-03:00'
   and not exists (select 1 from public.reservas r where r.aula_id = a.id);
select to_char(a.inicio at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI') as quando, a.atividade, a.vagas,
       (select count(*) from public.reservas r where r.aula_id = a.id) as reservas
  from public.aulas a
 where a.ativa and a.atividade ilike '%caiaque%'
   and a.inicio >= '2026-12-30T00:00:00-03:00' and a.inicio < '2026-12-31T00:00:00-03:00' order by a.inicio;
