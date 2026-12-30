-- 30/12: sai a Capoeira. Wakeboard e Caiaque saem por completo se ninguém tiver ingresso nem reserva do dia;
-- se alguém tiver, ficam só os horários com reserva (ou, sem reserva nenhuma, a grade como está). Pode rodar mais de uma vez.
drop table if exists compradores;
create temp table compradores as
select case when i.tipo ilike 'wake%' then 'wake' else 'caiaque' end as qual, i.tipo, i.qtd, i.email, i.origem
  from public.ingressos i
 where i.qtd > 0 and (i.tipo ilike 'wake%' or i.tipo ilike 'caiaque%') and (i.tipo like '%30/12' or i.tipo not like '%/12');
update public.aulas a set ativa = false
 where a.ativa and a.inicio >= '2026-12-30T00:00:00-03:00' and a.inicio < '2026-12-31T00:00:00-03:00'
   and (a.atividade ilike '%capoeira%'
     or ((a.atividade ilike '%wake%' or a.atividade ilike '%caiaque%')
         and not exists (select 1 from public.reservas r where r.aula_id = a.id)
         and (not exists (select 1 from compradores c where a.atividade ilike '%' || c.qual || '%')
              or exists (select 1 from public.aulas o join public.reservas r on r.aula_id = o.id
                          where o.ativa and o.atividade = a.atividade
                            and o.inicio >= '2026-12-30T00:00:00-03:00' and o.inicio < '2026-12-31T00:00:00-03:00'))));
select 'Tem ingresso' as situacao, c.tipo as atividade, c.qtd::text as qtd_ou_hora, h.nome, null as telefone, c.email, c.origem
  from compradores c left join public.habilitados h on h.email = c.email
union all
select case when a.ativa then 'Tem reserva' else 'Reserva cancelada' end, a.atividade, to_char(a.inicio at time zone 'America/Sao_Paulo', 'HH24:MI'), c.nome, c.telefone, c.email, null
  from public.aulas a join public.reservas r on r.aula_id = a.id join public.cadastros c on c.id = r.cadastro_id
 where a.inicio >= '2026-12-30T00:00:00-03:00' and a.inicio < '2026-12-31T00:00:00-03:00'
   and (a.atividade ilike '%capoeira%' or a.atividade ilike '%wake%' or a.atividade ilike '%caiaque%')
 order by 1 desc, 2, 4;
