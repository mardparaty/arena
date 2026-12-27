// =====================================================================
// MAR'D PARATY — configuração do app
// Troque os dois valores abaixo pelos do seu projeto Supabase:
// Supabase > Project Settings > API (ou "Connect")
// =====================================================================
window.MARD_CONFIG = {
  SUPABASE_URL: "https://kjhjziinzlzakxyqtjhq.supabase.co",
  SUPABASE_ANON_KEY: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImtqaGp6aWluemx6YWt4eXF0amhxIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTc4NjQ1OTUsImV4cCI6MjExMzQ0MDU5NX0.65tHPUcUXly6xbGgl6rxKRpC-Ye_4zkgKIPqBp6fSSI",

  // Textos do app
  EVENTO: "MAR'D PARATY",
  SUBTITULO: "Arena de Esportes & Wellness",
  LOCAL_PADRAO: "Beach Club",
  WHATSAPP: "5511975354938", // contato de ajuda que aparece no app
  GRUPO_AVISOS: "https://chat.whatsapp.com/Iq95iRZE4bU1LWaXxyMVr8", // link do grupo geral de avisos (WhatsApp); se vazio, o aviso do primeiro agendamento não aparece

  // Atividades vendidas à parte: quem não tem o ingresso vê a grade e recebe o convite para comprar
  LINK_COMPRA: "https://cart.ingresse.com/4f8607b2-b67a-468d-8b24-f8cabc582676/tickets", // link da página de venda na Ingresse (se vazio, o botão abre o WhatsApp)
  ATIVIDADES_PAGAS: {
    "Wakeboard": { nome: "Wakeboard", preco: "R$ 300,00", duracao: "saída de 40 min" },
    "Caiaque e Stand Up": { nome: "Passeio de Caiaque e Stand Up", preco: "R$ 60,00", duracao: "passeio de 30 min" },
    "Escuna": { nome: "Passeio + Sunset na Escuna", preco: "", duracao: "das 14h às 18h" }
  },

  // Painel dos professores (professor.html): código público que mostra a grade de todos, sem dados de clientes
  CODIGO_PROFESSORES: "0270b21080",

  // Professores (bodytech: false = não é da Bodytech: a foto aparece nas aulas, mas não na lista "Professores Bodytech"). "nome" precisa ser igual ao campo Professor da aula no painel
  // foto de capoeira na praia (Pexels, uso livre): pexels.com/photo/4238903
  FOTO_CAPOEIRA: "https://images.pexels.com/photos/4238903/pexels-photo-4238903.jpeg?auto=compress&cs=tinysrgb&w=900",

  PROFESSORES: [
    { nome: "Carol Neves", funcao: "Atleta", foto: "prof/carol.jpg" },
    { nome: "Laís Giannini", funcao: "Funcional", foto: "prof/lais.jpg" },
    { nome: "Ana Carolina Melo", funcao: "Pilates e Yoga", foto: "prof/ana.jpg" },
    { nome: "William Rodrigues", funcao: "Bike", foto: "prof/will.jpg" },
    { nome: "Thiago Ribeiro", funcao: "Capoeira", foto: "prof/thiago.jpg", bodytech: false },
    { nome: "Paulo Roberto", funcao: "Esportes de areia", foto: "prof/paulo.jpg", bodytech: false },
    { nome: "Hugo Batista", funcao: "Corrida", foto: "prof/hugo.jpg", bodytech: false },
    { nome: "MCP RJ", funcao: "Corrida", foto: "prof/hugo.jpg", bodytech: false } // mesmo professor: nome que ainda está nas aulas do banco
  ],

  // Tema de cada dia (do site mardparaty.com.br): nome e uma frase curta
  TEMAS: {
    "27/12": ["Ritual das Águas", "Corpo, natureza e energia."],
    "28/12": ["Ventos do Vale", "Mini campeonatos e pagode no pôr do sol."],
    "29/12": ["Som das Marés", "Treinos e praia de dia, festa à noite."],
    "30/12": ["Travessia das Tribos", "Trilha guarani, escuna e sunset."],
    "31/12": ["Maré Mansa", "Um dia leve antes da virada."]
  },

  // Shows e festas de cada dia (do site mardparaty.com.br), para a capa do dia: [quando, nome, atrações, onde]
  ATRACOES: {
    "27/12": { horario: "Beach Club aberto das 11h às 20h.", shows: [["A partir das 18h", "Festa de abertura", "Ashibah e Gudi. Open bar.", "Beach Club"]] },
    "28/12": { horario: "Beach Club aberto das 11h às 20h.", shows: [["Das 17h às 22h", "Sunset Ventos do Vale", "SambaLove", "Beach Club"]] },
    "29/12": { horario: "Beach Club aberto das 11h às 20h.", shows: [["No pôr do sol", "Sunset Som das Marés", "Aglomerou", "Beach Club"], ["A partir das 21h", "Vale do Vento", "DJ Levi e Lozanello. Open bar.", "Rodovia Rio-Santos, km 574"]] },
    "30/12": { horario: "Beach Club aberto das 11h às 20h.", shows: [["No pôr do sol", "Sunset Travessia das Tribos", "André Moraes", "Beach Club"], ["Das 14h às 18h", "Escuna Estrela da Manhã", "Sunset com DJs. Vendido à parte.", "Saída do Beach Club"]] },
    "31/12": { horario: "Beach Club aberto das 11h às 18h.", shows: [["A partir das 21h", "Réveillon da Maré", "Emmanuel Jal. Open bar e open food.", "Rodovia Rio-Santos, km 574"]] }
  },

  // Programação da planilha que ainda não tem reserva no app. Quando a atividade for mostrada no painel (com vagas), a linha daqui some sozinha.
  // Recados extras, além do que sai da grade: { dia: "2026-12-28", titulo: "...", texto: "...", links: [] }
  COMUNICADOS: [
    {"dia": "2026-12-27", "titulo": "Novos horários por causa do calor", "texto": "Em respeito a vocês e pelo bem-estar de todos, ajustamos os horários por conta do calor excessivo. As atividades seguem normalmente.\n\n• Aulas da manhã no Beach Club: 3 horas mais cedo (9h vira 6h, 10h vira 7h, 11h vira 8h, 12h vira 9h, 13h vira 10h).\n• Pausa das 11h às 14h para evitar o sol forte.\n• A partir das 14h: mesmos horários de antes.\n• Sua reserva continua valendo, no novo horário.\n\nVale a partir de amanhã, 28/12.", "links": []},
    {"dia": "2026-12-28", "titulo": "Novos horários por causa do calor", "texto": "Em respeito a vocês e pelo bem-estar de todos, ajustamos os horários por conta do calor excessivo. As atividades seguem normalmente.\n\n• Aulas da manhã no Beach Club: 3 horas mais cedo (9h vira 6h, 10h vira 7h, 11h vira 8h, 12h vira 9h, 13h vira 10h).\n• Pausa das 11h às 14h para evitar o sol forte.\n• A partir das 14h: mesmos horários de antes.\n• Sua reserva continua valendo, no novo horário.\n• Cachoeira: mesmos horários de antes.", "links": []},
    {"dia": "2026-12-28", "titulo": "Wakeboard: horário a combinar", "texto": "Uma saída, em horário combinado com quem quiser ir. Agende pelo WhatsApp.", "links": [["Agendar no WhatsApp", "https://wa.me/5511975354938"]]},
    {"dia": "2026-12-29", "titulo": "Novos horários por causa do calor", "texto": "Em respeito a vocês e pelo bem-estar de todos, ajustamos os horários por conta do calor excessivo. As atividades seguem normalmente.\n\n• Aulas da manhã no Beach Club: 3 horas mais cedo (9h vira 6h, 10h vira 7h, 11h vira 8h, 12h vira 9h, 13h vira 10h).\n• Pausa das 11h às 14h para evitar o sol forte.\n• A partir das 14h: mesmos horários de antes.\n• Sua reserva continua valendo, no novo horário.", "links": []},
    {"dia": "2026-12-29", "titulo": "Wakeboard: horário a combinar", "texto": "Uma saída, em horário combinado com quem quiser ir. Agende pelo WhatsApp.", "links": [["Agendar no WhatsApp", "https://wa.me/5511975354938"]]},
    {"dia": "2026-12-30", "titulo": "Novos horários por causa do calor", "texto": "Em respeito a vocês e pelo bem-estar de todos, ajustamos os horários por conta do calor excessivo. As atividades seguem normalmente.\n\n• Aulas da manhã no Beach Club: 3 horas mais cedo (9h vira 6h, 10h vira 7h, 11h vira 8h, 12h vira 9h, 13h vira 10h).\n• Pausa das 11h às 14h para evitar o sol forte.\n• A partir das 14h: mesmos horários de antes.\n• Sua reserva continua valendo, no novo horário.", "links": []},
    {"dia": "2026-12-30", "titulo": "Wakeboard: horário a combinar", "texto": "Uma saída, em horário combinado com quem quiser ir. Agende pelo WhatsApp.", "links": [["Agendar no WhatsApp", "https://wa.me/5511975354938"]]},
    {"dia": "2026-12-31", "titulo": "Novos horários por causa do calor", "texto": "Em respeito a vocês e pelo bem-estar de todos, ajustamos os horários por conta do calor excessivo. As atividades seguem normalmente.\n\n• Aulas da manhã no Beach Club: 3 horas mais cedo (9h vira 6h, 10h vira 7h, 11h vira 8h, 12h vira 9h, 13h vira 10h).\n• Pausa das 11h às 14h para evitar o sol forte.\n• A partir das 14h: mesmos horários de antes.\n• Sua reserva continua valendo, no novo horário.\n• Dia 31: Yoga 7h, Pilates 8h, Alongamento 9h.", "links": []},
  ],
  PROGRAMACAO: [
    { dia: "27/12", ini: "10:00", fim: "12:00", nome: "Academia", cat: "Treinos", local: "Beach Club", situacao: "Em breve", emoji: "🏋️" },
    { dia: "27/12", ini: "14:00", fim: "16:00", nome: "Academia", cat: "Treinos", local: "Beach Club", situacao: "Em breve", emoji: "🏋️" },
    { dia: "28/12", ini: "07:00", fim: "09:00", nome: "Academia", cat: "Treinos", local: "Beach Club", situacao: "Em breve", emoji: "🏋️" },
    { dia: "28/12", ini: "14:00", fim: "16:00", nome: "Academia", cat: "Treinos", local: "Beach Club", situacao: "Em breve", emoji: "🏋️" },
    { dia: "29/12", ini: "07:00", fim: "09:00", nome: "Academia", cat: "Treinos", local: "Beach Club", situacao: "Em breve", emoji: "🏋️" },
    { dia: "29/12", ini: "14:00", fim: "16:00", nome: "Academia", cat: "Treinos", local: "Beach Club", situacao: "Em breve", emoji: "🏋️" },
    { dia: "30/12", ini: "07:00", fim: "09:00", nome: "Academia", cat: "Treinos", local: "Beach Club", situacao: "Em breve", emoji: "🏋️" },
    { dia: "30/12", ini: "14:00", fim: "16:00", nome: "Academia", cat: "Treinos", local: "Beach Club", situacao: "Em breve", emoji: "🏋️" },
    { dia: "27/12", ini: "18:00", fim: "22:00", nome: "Sunset no Beach Club", cat: "Experiências", local: "Beach Club", situacao: "Sem reserva", emoji: "🌅" },
    { dia: "28/12", ini: "07:00", fim: "09:00", nome: "Mini torneio de Beach Tennis", cat: "Mini campeonato", local: "Beach Club", situacao: "Inscrições em breve", emoji: "🏆" },
    { dia: "28/12", ini: "14:00", fim: "16:00", nome: "Mini torneio de Futevôlei", cat: "Mini campeonato", local: "Beach Club", situacao: "Inscrições em breve", emoji: "🏆" },
    { dia: "28/12", ini: "17:00", fim: "22:00", nome: "Sunset no Beach Club", cat: "Experiências", local: "Beach Club", situacao: "Sem reserva", emoji: "🌅" },
    { dia: "30/12", ini: "07:00", fim: "10:00", nome: "Trekking Tribo Indígena", cat: "Experiências", local: "Saída do Beach Club, até a Aldeia Itaxim Guarani", situacao: "Inscrições em breve", emoji: "🥾" },
    { dia: "30/12", ini: "07:00", fim: "09:00", nome: "Mini torneio de Vôlei de Dupla", cat: "Mini campeonato", local: "Beach Club", situacao: "Inscrições em breve", emoji: "🏆" },
    { dia: "30/12", ini: "14:00", fim: "16:00", nome: "Mini torneio de Vôlei de Dupla", cat: "Mini campeonato", local: "Beach Club", situacao: "Inscrições em breve", emoji: "🏆" },
    { dia: "31/12", ini: "07:00", fim: "11:00", nome: "Bike livre", cat: "Treinos", local: "Arena Bodytech", situacao: "Livre", emoji: "🚴" },
    { dia: "31/12", ini: "07:00", fim: "11:00", nome: "Academia livre", cat: "Treinos", local: "Arena Bodytech", situacao: "Livre", emoji: "🏋️" },
    { dia: "31/12", ini: "07:00", fim: "11:00", nome: "Futevôlei, Beach Tennis e Vôlei livres", cat: "Clínicas", local: "Quadra do Beach Club", situacao: "Livre", emoji: "🏐" }
  ],

  // Uma linha sobre cada atividade: vale a primeira cujo trecho aparece no nome (sem acento)
  EXPLICA: [
    ["escuna", "Pôr do sol navegando pela baía"], ["wake", "Manobras na água, com instrutor"], ["caiaque", "Remada tranquila pela baía"],
    ["yoga", "Respiração e equilíbrio"], ["pilates", "Força, postura e controle"], ["along", "Mobilidade e relaxamento"],
    ["bike", "Pedal em grupo à beira-mar"], ["corrida", "5 km em grupo pela praia"], ["campeonato", "Disputa na areia, com prêmios"],
    ["tennis", "Fundamentos e jogo na areia"], ["futevolei", "Técnica e jogo com professor"], ["volei", "Jogo em dupla na areia"],
    ["capoeira", "Roda, música e movimento na areia"], ["funcional", "Circuito de força na areia"], ["academia", "Treino livre ao ar livre"]
  ]
};
