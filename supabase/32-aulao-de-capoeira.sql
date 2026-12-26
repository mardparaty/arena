-- Novo nome da aula de capoeira (pedido do cliente em 26/12).
update public.aulas set atividade = 'Aulão de Capoeira' where atividade = 'Roda de Capoeira'
returning atividade, inicio at time zone 'America/Sao_Paulo' as quando, instrutor, vagas;
