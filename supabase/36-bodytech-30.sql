-- 30/12, sol forte: manhã 1h mais cedo e nenhuma aula entre 11h e 15h (a Escuna não muda); Funcional das 15h cancelado. Pode rodar mais de uma vez.
do $$
begin
  if exists (select 1 from public.aulas where ativa and atividade = 'Pilates' and inicio = '2026-12-30T10:00:00-03:00') then
    update public.aulas a set inicio = ('2026-12-30 ' || t.para)::timestamp at time zone 'America/Sao_Paulo'
      from (values ('Yoga','09:00','08:00'), ('Pilates','10:00','09:00'), ('Alongamento','11:00','10:00'),
                   ('Treino funcional','10:00','09:00'), ('Treino funcional','11:00','10:00'),
                   ('Bike Experience','09:00','08:00'), ('Bike Experience','10:00','09:00'), ('Bike Experience','11:00','10:00')) t(nome, de, para)
     where a.ativa and a.atividade = t.nome
       and a.inicio = ('2026-12-30 ' || t.de)::timestamp at time zone 'America/Sao_Paulo';
  end if;
  update public.aulas a set inicio = a.inicio - interval '1 hour'
   where a.ativa and ((a.atividade = 'Corrida 5K' and a.inicio = '2026-12-30T09:00:00-03:00')
      or (a.atividade = 'Academia Livre' and a.inicio in ('2026-12-30T10:00:00-03:00', '2026-12-30T10:40:00-03:00', '2026-12-30T11:20:00-03:00')));
  update public.aulas set ativa = false
   where ativa and inicio >= '2026-12-30T11:00:00-03:00' and inicio < '2026-12-30T15:00:00-03:00'
     and atividade not ilike '%escuna%';
  update public.aulas set ativa = false
   where ativa and atividade = 'Treino funcional' and inicio in ('2026-12-30T08:00:00-03:00', '2026-12-30T15:00:00-03:00');
end $$;
with dia as (
  select a.id, a.atividade, a.ativa, a.inicio, a.inicio + make_interval(mins => a.duracao_min) as fim, r.cadastro_id
    from public.aulas a join public.reservas r on r.aula_id = a.id
   where a.inicio >= '2026-12-30T00:00:00-03:00' and a.inicio < '2026-12-31T00:00:00-03:00')
select case when d.ativa then 'Duas aulas juntas' else 'Aula cancelada' end as motivo,
       to_char(d.inicio at time zone 'America/Sao_Paulo', 'HH24:MI') as hora, d.atividade, c.nome, c.telefone, c.email
  from dia d join public.cadastros c on c.id = d.cadastro_id
 where not d.ativa or exists (select 1 from dia o join public.aulas x on x.id = o.id and x.ativa
         where o.cadastro_id = d.cadastro_id and o.id <> d.id and o.inicio < d.fim and d.inicio < o.fim)
 order by 1, c.nome, d.inicio;
