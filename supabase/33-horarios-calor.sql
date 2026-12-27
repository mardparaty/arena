-- MAR'D PARATY: calor. Aulas das 9h às 13h (28 a 31/12) passam para 3h mais cedo; reservas continuam.
do $$
begin
  if exists (select 1 from public.aulas where ativa and (inicio at time zone 'America/Sao_Paulo')::date between '2026-12-28' and '2026-12-30'
             and (inicio at time zone 'America/Sao_Paulo')::time = '06:00') then
    raise exception 'Os novos horários já foram aplicados.';
  end if;

  -- wake (horário a combinar) e caiaque da pausa: saem só os horários sem reserva
  update public.aulas a set ativa = false
   where (a.inicio at time zone 'America/Sao_Paulo')::date between '2026-12-28' and '2026-12-31'
     and (a.atividade ilike 'wake%' or (a.atividade ilike '%caiaque%'
          and (a.inicio at time zone 'America/Sao_Paulo')::time >= '11:00' and (a.inicio at time zone 'America/Sao_Paulo')::time < '14:00'))
     and not exists (select 1 from public.reservas r where r.aula_id = a.id);

  -- manhã 3h mais cedo (a cachoeira não muda)
  update public.aulas set inicio = inicio - interval '3 hours'
   where (inicio at time zone 'America/Sao_Paulo')::date between '2026-12-28' and '2026-12-31'
     and (inicio at time zone 'America/Sao_Paulo')::time >= '09:00' and (inicio at time zone 'America/Sao_Paulo')::time < '14:00'
     and coalesce(local, '') not ilike '%cachoeira%'
     and atividade not ilike 'wake%' and atividade not ilike '%caiaque%';

  update public.aulas set atividade = 'Academia' where atividade = 'Academia com influenciador';
end $$;

-- confira: quem ficou com duas aulas no mesmo horário (vazio = tudo certo)
select r.email, to_char(a.inicio at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI') as quando, string_agg(a.atividade, ' + ') as aulas
  from public.reservas r join public.aulas a on a.id = r.aula_id
 where (a.inicio at time zone 'America/Sao_Paulo')::date between '2026-12-28' and '2026-12-31'
 group by r.email, a.inicio having count(*) > 1 order by a.inicio;
