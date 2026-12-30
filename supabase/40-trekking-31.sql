-- Trekking Tribo Indígena: 31/12, 10h às 13h, 30 vagas, inscrições abertas. Pode rodar mais de uma vez.
insert into public.aulas (atividade, categoria, inicio, duracao_min, vagas, local, ativa)
select 'Trekking Tribo Indígena', 'Experiências', '2026-12-31T10:00:00-03:00', 180, 30, 'Saída do Beach Club, até a Aldeia Itaxim Guarani', true
 where not exists (select 1 from public.aulas where atividade = 'Trekking Tribo Indígena'
                    and inicio >= '2026-12-31T00:00:00-03:00' and inicio < '2027-01-01T00:00:00-03:00');
update public.aulas set ativa = true, vagas = 30, inicio = '2026-12-31T10:00:00-03:00', duracao_min = 180, observacao = null
 where atividade = 'Trekking Tribo Indígena' and inicio >= '2026-12-31T00:00:00-03:00' and inicio < '2027-01-01T00:00:00-03:00';
select to_char(a.inicio at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI') as quando, a.atividade, a.vagas, a.ativa,
       (select count(*) from public.reservas r where r.aula_id = a.id) as inscritos
  from public.aulas a where a.atividade = 'Trekking Tribo Indígena' order by a.inicio;
