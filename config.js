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

  // Professores Bodytech: "nome" precisa ser igual ao campo Professor da aula no painel
  PROFESSORES: [
    { nome: "Pamela", funcao: "Supervisora", foto: "" },
    { nome: "Carol Neves", funcao: "Atleta influencer", foto: "prof/carol.jpg" },
    { nome: "Laís Giannini", funcao: "Funcional", foto: "prof/lais.jpg" },
    { nome: "Ana Carolina Melo", funcao: "Pilates e Yoga", foto: "" },
    { nome: "William Rodrigues", funcao: "Bike", foto: "prof/will.jpg" }
  ]
};
