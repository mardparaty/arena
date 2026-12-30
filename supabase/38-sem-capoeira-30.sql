-- 30/12: sai o Aulão de Capoeira (professor na Escuna) e o Caiaque fica só às 17h (horário com reserva não é retirado). Pode rodar mais de uma vez.
update public.aulas a set ativa = false
 where a.ativa and a.inicio >= '2026-12-30T00:00:00-03:00' and a.inicio < '2026-12-31T00:00:00-03:00'
   and (a.atividade ilike '%capoeira%'
        or (a.atividade ilike '%caiaque%' and a.inicio <> '2026-12-30T17:00:00-03:00'
            and not exists (select 1 from public.reservas r where r.aula_id = a.id)));
select a.atividade, c.nome, c.telefone, c.email
  from public.aulas a join public.reservas r on r.aula_id = a.id join public.cadastros c on c.id = r.cadastro_id
 where not a.ativa and a.atividade ilike '%capoeira%'
   and a.inicio >= '2026-12-30T00:00:00-03:00' and a.inicio < '2026-12-31T00:00:00-03:00' order by c.nome;
