-- 31/12: Yoga às 9h, Pilates e Alongamento encerrados, Trekking às 10h com chegada e distância. Pode rodar mais de uma vez.
update public.aulas set inicio = '2026-12-31T09:00:00-03:00'
 where ativa and atividade = 'Yoga' and inicio = '2026-12-31T10:00:00-03:00';
update public.aulas set ativa = false
 where atividade in ('Pilates', 'Alongamento') and inicio >= '2026-12-31T00:00:00-03:00' and inicio < '2027-01-01T00:00:00-03:00';
update public.aulas set local = 'Saída do Beach Club, até a Aldeia Itaxim Guarani (Estrada de Paraty-Mirim), a cerca de 17 km'
 where ativa and atividade = 'Trekking Tribo Indígena' and inicio = '2026-12-31T10:00:00-03:00';
select case when a.ativa then to_char(a.inicio at time zone 'America/Sao_Paulo', 'HH24:MI') else 'ENCERRADA' end as situacao, a.atividade, c.nome, c.telefone
  from public.aulas a
  left join public.reservas r on r.aula_id = a.id
  left join public.cadastros c on c.id = r.cadastro_id
 where a.atividade in ('Yoga', 'Pilates', 'Alongamento', 'Trekking Tribo Indígena')
   and a.inicio >= '2026-12-31T00:00:00-03:00' and a.inicio < '2027-01-01T00:00:00-03:00'
 order by 1, 2, 3;
