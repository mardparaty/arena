// Páginas só para quem entrou com o e-mail do ingresso. Sem sessão válida, vai para a tela de entrada.
(() => {
  const CFG = window.MARD_CONFIG, raiz = document.documentElement;
  const pagina = /cachoeira/.test(location.pathname) ? "cachoeira" : "comunicado";
  const entrar = () => location.replace("./?volta=" + pagina);
  raiz.style.visibility = "hidden";
  let token = null; try { token = localStorage.getItem("mard_token3"); } catch (e) {}
  if (!token) return entrar();
  fetch(`${CFG.SUPABASE_URL}/rest/v1/rpc/cliente_dados`, { method: "POST", headers: { apikey: CFG.SUPABASE_ANON_KEY, Authorization: "Bearer " + CFG.SUPABASE_ANON_KEY, "Content-Type": "application/json" }, body: JSON.stringify({ p_token: token }) })
    .then(async r => {
      if (r.ok) { raiz.style.visibility = ""; return; }
      const j = await r.json().catch(() => ({}));
      if (/SESSAO_EXPIRADA/.test(j.message || "")) { try { localStorage.removeItem("mard_token3"); } catch (e) {} return entrar(); }
      throw new Error();
    })
    .catch(() => { document.body.textContent = "Não foi possível confirmar seu acesso. Verifique a conexão e atualize a página."; raiz.style.visibility = ""; });
})();
