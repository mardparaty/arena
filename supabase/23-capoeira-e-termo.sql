-- MAR'D PARATY — Roda de Capoeira (25 vagas) e novo Termo (saúde, riscos, menores). Pode rodar mais de uma vez.
insert into public.aulas (atividade, categoria, inicio, duracao_min, vagas, local, ativa)
select 'Roda de Capoeira', 'Experiências', d::timestamptz, 60, 25, 'Areia (local a confirmar)', true
  from (values ('2026-12-28T16:00:00-03:00'), ('2026-12-30T16:00:00-03:00')) v(d)
 where not exists (select 1 from public.aulas a where a.atividade = 'Roda de Capoeira' and a.inicio = d::timestamptz);

-- termo novo: todo mundo precisa ler e aceitar de novo antes da próxima reserva
update public.config set termos_versao = 2 where id = 1 and termos_versao < 2;

select atividade, to_char(inicio at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI') as quando, vagas from public.aulas where atividade = 'Roda de Capoeira' order by inicio;
