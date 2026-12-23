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
  ]
};
