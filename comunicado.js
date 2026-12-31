// Comunicado do dia: montado a partir da grade, por local. Cada cartão abre ao tocar.
(() => {
  const TZ = "America/Sao_Paulo";
  const el = (t, txt, cls) => { const e = document.createElement(t); if (cls) e.className = cls; if (txt != null) e.textContent = txt; return e; };
  const diaDe = iso => new Intl.DateTimeFormat("en-CA", { timeZone: TZ }).format(new Date(iso));
  const hora = iso => new Intl.DateTimeFormat("pt-BR", { timeZone: TZ, hour: "2-digit", minute: "2-digit" }).format(new Date(iso)).replace(":00", "h").replace(":", "h");
  const mapa = q => "https://www.google.com/maps/search/?api=1&query=" + encodeURIComponent(q);
  const CARONAS = "https://chat.whatsapp.com/KpQZyaGFHIN67fYuqkGYYm?s=cl&p=i&iam=2";
  // lotado: todas as vagas reservadas. A área do aluno traz "ocupadas"; o painel público traz "inscritos" como número.
  const cheia = a => a.vagas > 0 && (typeof a.ocupadas === "number" ? a.ocupadas : a.inscritos) >= a.vagas;

  function cartao(titulo, resumo, linhas, textos, links) {
    const d = el("details", null, "mc"), s = el("summary"), c = el("div", null, "mc-corpo");
    s.append(el("b", titulo), el("span", resumo)); s.firstChild.textContent = titulo; s.lastChild.textContent = resumo;
    if (linhas.length) { const u = el("ul"); linhas.forEach(([t, n]) => { const li = el("li"); li.append(el("b", t), el("span", n)); u.appendChild(li); }); c.appendChild(u); }
    textos.forEach(t => c.appendChild(el("p", t)));
    if (links.length) { const l = el("div", null, "mc-links"); links.forEach(([t, u]) => { const a = el("a", t); a.href = u; if (/^https:/.test(u)) { a.target = "_blank"; a.rel = "noopener"; } l.appendChild(a); }); c.appendChild(l); }
    d.append(s, c); return d;
  }

  // yoga, pilates e alongamento aparecem primeiro; o resto segue a ordem do horário
  const peso = a => { const i = ["yoga", "pilates", "along"].findIndex(x => a.atividade.toLowerCase().includes(x)); return i < 0 ? 3 : i; };
  // junta as turmas de mesmo nome: uma linha por atividade (Bike 09h, 10h, 11h...)
  function porAtividade(lista) {
    const m = new Map();
    [...lista].sort((a, b) => peso(a) - peso(b)).forEach(a => { if (!m.has(a.atividade)) m.set(a.atividade, []); m.get(a.atividade).push(hora(a.inicio) + (cheia(a) ? " (lotado)" : "")); });
    return [...m].map(([nome, horas]) => [nome, horas.join(" · ")]);
  }
  const resumo = lista => { const n = porAtividade(lista).map(x => x[0]); return n.length > 3 ? `${n.slice(0, 3).join(", ")} e mais ${n.length - 3}` : n.join(", "); };

  window.comunicadoDoDia = (aulas, dia, opcoes = {}) => {
    const todas = (aulas || []).filter(a => diaDe(a.inicio) === dia).sort((a, b) => new Date(a.inicio) - new Date(b.inicio));
    const aldeia = todas.filter(a => /trekking|tribo/i.test(a.atividade)), doDia = todas.filter(a => !aldeia.includes(a)); // a visita à aldeia tem cartão próprio
    const onde = re => doDia.filter(a => re.test(a.local || ""));
    const cach = onde(/cachoeira/i), beach = onde(/beach club|arena bodytech|praia|areia/i), pousada = onde(/pousada jabaquara/i), outros = doDia.filter(a => !cach.includes(a) && !beach.includes(a) && !pousada.includes(a));
    const out = [];
    ((window.MARD_CONFIG || {}).COMUNICADOS || []).filter(m => m.dia === dia).forEach(m => out.push(cartao("📢 " + m.titulo, "Toque para ler", [], [m.texto], m.links || [])));
    if (aldeia.length) out.push(cartao("🌿 Aldeia Itaxim Guarani", `Trekking das Tribos · ${hora(aldeia[0].inicio)}, encontro na aldeia`, [["Encontro direto na aldeia", hora(aldeia[0].inicio)], ["Distância do Beach Club", "Cerca de 17 km, 30 min de carro"]],
      ["É uma visita a um local de cultura indígena.", "Estrada de Paraty-Mirim, Paraty, RJ, 23970-000", "O encontro é lá mesmo. Observe o tempo de trajeto e saia com folga para chegar no horário."],
      [["Ver mapa até a aldeia", mapa("Aldeia Itaxim Guarani M'Biá Paraty Mirim")], ["Grupo de transfer", CARONAS]]));
    if (cach.length) out.push(cartao("💧 Cachoeira das Sete Quedas", resumo(cach), porAtividade(cach),
      ["Estrada da Pedra Branca, Paraty, RJ, 23970-000", "Saia cedo. Tem trecho de terra: vá com calma e, de preferência, de carro alto.", "Leve água, toalha, repelente e calçado que não escorregue.", "Em caso de chuva ou mau tempo, a aula pode ser cancelada ou remarcada."],
      [["Ver mapa até a cachoeira", mapa("Cachoeira das Sete Quedas Paraty")], ["Grupo de caronas", CARONAS], ...(dia === "2026-12-27" && !opcoes.semCartaz ? [["Ver o cartaz", "cachoeira.html"]] : [])]));
    if (beach.length) out.push(cartao("🏖️ Beach Club", resumo(beach), porAtividade(beach), ["Avenida Jabaquara, 115, Paraty, RJ"], [["Ver mapa até o Beach Club", mapa("Avenida Jabaquara 115 Paraty RJ")]]));
    if (pousada.length) out.push(cartao("🧘 Pousada Jabaquara", resumo(pousada), porAtividade(pousada), ["Rua Dom Pedro I, 16, Jabaquara, Paraty, RJ"], [["Ver mapa até a pousada", mapa("Pousada Jabaquara, Rua Dom Pedro I, 16, Paraty RJ")]]));
    if (outros.length) out.push(cartao("📍 Outros locais", resumo(outros), porAtividade(outros).map(([n, h]) => [n, `${h} · ${outros.find(a => a.atividade === n).local || "Local a confirmar"}`]), [], []));
    return out;
  };

  const css = el("style", `.mc{color-scheme:only light;background:#F0D6A0;color:#0A110F;border-radius:20px;margin:10px 0;text-align:left}
.mc summary{list-style:none;cursor:pointer;display:grid;grid-template-columns:1fr auto;gap:2px 12px;padding:16px 18px;min-height:44px}
.mc summary::-webkit-details-marker{display:none}
.mc summary b{font-size:18px;font-weight:700;color:#0A110F}.mc summary span{grid-column:1;font-size:14px;color:#0A110F}
.mc summary::after{content:"+";grid-column:2;grid-row:1/span 2;align-self:center;font-size:24px;font-weight:300}
.mc[open] summary::after{content:"−"}
.mc-corpo{padding:0 18px 18px;font-size:15px;line-height:1.45}
.mc ul{list-style:none;margin:0 0 12px;padding:0}.mc li{display:flex;flex-direction:column;padding:9px 0;border-top:1px solid #C9AE75}.mc li b,.mc li span{color:#0A110F}
.mc p{margin:0 0 8px;white-space:pre-line;color:#0A110F}
.mc-links{display:flex;flex-wrap:wrap;gap:8px;margin-top:12px}.mc-links a{display:inline-flex;align-items:center;min-height:44px;padding:0 16px;border-radius:999px;background:#0A110F;color:#fff;font-weight:700;font-size:14px;text-decoration:none}`);
  document.head.appendChild(css);
})();
