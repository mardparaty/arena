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
  WHATSAPP: "5511999292108", // contato de ajuda que aparece no app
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

  // Professores Bodytech: "nome" precisa ser igual ao campo Professor da aula no painel
  PROFESSORES: [
    { nome: "Carol Neves", funcao: "Atleta", foto: "prof/carol.jpg" },
    { nome: "Laís Giannini", funcao: "Funcional", foto: "prof/lais.jpg" },
    { nome: "Ana Carolina Melo", funcao: "Pilates e Yoga", foto: "prof/ana.jpg" },
    { nome: "William Rodrigues", funcao: "Bike", foto: "prof/will.jpg" }
  ],

  // Tema de cada dia (do site mardparaty.com.br): nome e uma frase curta
  TEMAS: {
    "27/12": ["Ritual das Águas", "Corpo, natureza e energia."],
    "28/12": ["Ventos do Vale", "Mini campeonatos e pagode no pôr do sol."],
    "29/12": ["Som das Marés", "Treinos e praia de dia, festa à noite."],
    "30/12": ["Travessia das Tribos", "Trilha guarani, escuna e sunset."],
    "31/12": ["Maré Mansa", "Um dia leve antes da virada."]
  },

  // Uma linha sobre cada atividade: vale a primeira cujo trecho aparece no nome (sem acento)
  EXPLICA: [
    ["escuna", "Pôr do sol navegando pela baía"], ["wake", "Manobras na água, com instrutor"], ["caiaque", "Remada tranquila pela baía"],
    ["yoga", "Respiração e equilíbrio"], ["pilates", "Força, postura e controle"], ["along", "Mobilidade e relaxamento"],
    ["bike", "Pedal em grupo à beira-mar"], ["corrida", "5 km em grupo pela praia"], ["campeonato", "Disputa na areia, com prêmios"],
    ["tennis", "Fundamentos e jogo na areia"], ["futevolei", "Técnica e jogo com professor"], ["volei", "Jogo em dupla na areia"],
    ["funcional", "Circuito de força na areia"], ["academia", "Treino livre ao ar livre"]
  ]
};
