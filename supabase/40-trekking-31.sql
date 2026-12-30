-- Trekking Tribo Indígena: 31/12, 10h às 13h, 30 vagas, inscrições abertas; sai a Capoeira de 30/12. Pode rodar mais de uma vez.
insert into public.aulas (atividade, categoria, inicio, duracao_min, vagas, local, ativa)
select 'Trekking Tribo Indígena', 'Experiências', '2026-12-31T10:00:00-03:00', 180, 30, 'Saída do Beach Club, até a Aldeia Itaxim Guarani', true
 where not exists (select 1 from public.aulas where atividade = 'Trekking Tribo Indígena'
                    and inicio >= '2026-12-31T00:00:00-03:00' and inicio < '2027-01-01T00:00:00-03:00');
update public.aulas set ativa = true, vagas = 30, inicio = '2026-12-31T10:00:00-03:00', duracao_min = 180, observacao = null
 where atividade = 'Trekking Tribo Indígena' and inicio >= '2026-12-31T00:00:00-03:00' and inicio < '2027-01-01T00:00:00-03:00';
update public.aulas set ativa = false
 where atividade ilike '%capoeira%' and inicio >= '2026-12-30T00:00:00-03:00' and inicio < '2026-12-31T00:00:00-03:00';
select 'Trekking 31/12 aberto' as situacao, a.vagas || ' vagas' as nome, to_char(a.inicio at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI') as telefone_ou_hora, null as email
  from public.aulas a where a.ativa and a.atividade = 'Trekking Tribo Indígena'
union all
select 'Avisar: Capoeira cancelada', c.nome, c.telefone, c.email
  from public.aulas a join public.reservas r on r.aula_id = a.id join public.cadastros c on c.id = r.cadastro_id
 where a.atividade ilike '%capoeira%' and a.inicio >= '2026-12-30T00:00:00-03:00' and a.inicio < '2026-12-31T00:00:00-03:00'
 order by 1 desc, 2;
