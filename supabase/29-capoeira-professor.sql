-- MAR'D PARATY — Roda de Capoeira com o professor Thiago Ribeiro, 25 vagas.
update public.aulas set instrutor = 'Thiago Ribeiro', vagas = 25 where atividade = 'Roda de Capoeira'
returning atividade, inicio at time zone 'America/Sao_Paulo' as quando, instrutor, vagas;
