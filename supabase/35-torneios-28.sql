-- Mini torneios de 28/12 (pedido do cliente): Futevôlei 10h às 12h, Beach Tennis 14h às 16h, abertos com 20 vagas cada.
-- Quem já se inscreveu continua inscrito no mesmo torneio, no horário novo. Pode rodar mais de uma vez.
begin;
update public.aulas a set inicio = t.ini, vagas = greatest(a.vagas, 20), ativa = true, observacao = null
  from (values ('Mini torneio de Futevôlei', '2026-12-28T10:00:00-03:00'::timestamptz),
               ('Mini torneio de Beach Tennis', '2026-12-28T14:00:00-03:00'::timestamptz)) t(nome, ini)
 where a.atividade = t.nome and (a.inicio at time zone 'America/Sao_Paulo')::date = '2026-12-28';
insert into public.aulas (atividade, categoria, inicio, duracao_min, vagas, local, ativa)
select t.nome, 'Mini campeonato', t.ini, 120, 20, 'Beach Club', true
  from (values ('Mini torneio de Futevôlei', '2026-12-28T10:00:00-03:00'::timestamptz),
               ('Mini torneio de Beach Tennis', '2026-12-28T14:00:00-03:00'::timestamptz)) t(nome, ini)
 where not exists (select 1 from public.aulas a where a.atividade = t.nome
                     and (a.inicio at time zone 'America/Sao_Paulo')::date = '2026-12-28');
commit;
select to_char(a.inicio at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI') as quando, a.atividade, a.vagas, a.ativa,
       (select count(*) from public.reservas r where r.aula_id = a.id) as inscritos,
       (select count(*) from public.reservas r where r.aula_id = a.id and exists (
          select 1 from public.reservas r2 join public.aulas o on o.id = r2.aula_id
           where r2.cadastro_id = r.cadastro_id and o.id <> a.id
             and o.inicio < a.inicio + make_interval(mins => a.duracao_min)
             and a.inicio < o.inicio + make_interval(mins => o.duracao_min))) as com_conflito
  from public.aulas a where a.atividade like 'Mini torneio%' and a.inicio < '2026-12-29T00:00:00-03:00' order by a.inicio;
