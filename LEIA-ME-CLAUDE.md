# App da Arena — Mar'D Paraty (Réveillon 2027)

Guia para quem for continuar o trabalho, pessoa ou Claude.

## Onde está cada coisa

- **App dos clientes:** https://mardparaty.github.io/arena/ (`index.html`, `config.js`)
- **Painel dos professores:** https://mardparaty.github.io/arena/professor.html (`professor.html`). Link único e sem senha: cada um escolhe o nome. Usa a função `professor_grade` com o `CODIGO_PROFESSORES` do `config.js`.
- **Painel da equipe:** https://mardparaty.github.io/arena/admin.html. Login: marketing@suttonsp.com.br, com a senha que só o Leonardo tem. Novos administradores: incluir o e-mail na tabela `admins` e usar "Primeiro acesso" no painel para criar a senha.
- **Código:** repositório GitHub `mardparaty/arena`. O GitHub Pages publica a branch `main`, na raiz.
- **Banco:** Supabase, projeto `mard-arena` (ref `kjhjziinzlzakxyqtjhq`, região sa-east-1). Os scripts SQL estão em `supabase/`, numerados na ordem em que foram aplicados.

## Como funciona

- O cliente entra só com o **e-mail da compra** (fase de testes). Para voltar a exigir cadastro com nome e WhatsApp, use o `index.html` do commit `39a0225` como referência.
- Os clientes não acessam tabelas diretamente. Tudo passa por funções `SECURITY DEFINER`: `cliente_entrar_email`, `cliente_dados` e `definir_inscritos` / `definir_inscritos_opcoes`.
- **Ingressos** (tabela `ingressos`):
  - Passaporte: 27 a 31/12.
  - Mini pacote: 29 a 31/12.
  - Wellness: Passaporte, Mini pacote e **Avulso DD/12 só no dia da festa** (festa + pacote diário/retirada da pulseira). Regra atual em supabase/25, que substitui o 24 — pedido do cliente em 25/12. Festa sem pacote diário não entra no app. Pacote diário com data ("DD/12 | PACOTES ESPORTES") libera o próprio dia mesmo sem festa (supabase/26, ingresse_alvo).
  - Atividades pagas (Escuna, Wakeboard, Caiaque e Stand Up) liberam só a própria atividade.
- **Atividades exclusivas** (`aulas.tipo_exigido`):
  - Quais são: Wakeboard, Caiaque e Stand Up (a pessoa escolhe a opção) e Escuna.
  - Todos veem essas aulas, mas só reserva quem tem o ingresso: 1 ingresso dá 1 reserva.
  - Wakeboard e Caiaque e Stand Up valem somente no dia comprado: os tipos levam o dia, de `Wakeboard 27/12` a `Caiaque e Stand Up 30/12` (`supabase/16` e `17`).
  - Quem não tem o ingresso vê o botão "Comprar ingresso", que usa `LINK_COMPRA` do `config.js`.
- **Carteira:** até 3 aulas normais por pessoa por dia (`config.max_por_dia`). As exclusivas não contam.
- **Atualização automática:** um Apps Script na conta Google do Leonardo lê a aba **Mailing** da planilha da Ingresse a cada 30 min e chama `importar_mailing(token, linhas)`.
  - Linhas com `origem = 'manual'` não são mexidas: contas de teste e liberações feitas à mão.
  - O histórico fica em `sync_log`.
  - O token fica em `sync_config`, e esse arquivo não deve ir para o GitHub.

## Para continuar em outra conversa do Claude

1. Conecte os conectores **Supabase** e **GitHub** com as mesmas contas. Para mexer nas planilhas, conecte também o **Google Sheets**.
2. Peça ao Claude para ler este arquivo no repositório `mardparaty/arena`.
3. Para publicar uma mudança no app, faça commit e push na `main`. O site atualiza em 1 a 2 minutos.

## Visual dos painéis (24/12, noite)
- Cara de aplicativo (referência: Academia PointFit no Behance), sempre com as cores de Paraty em versão escura: fundo `#071F1B`, cartões `#0E2F29`/`#16433A`, destaque areia `#F0D6A0`, texto cal `#F6F3EC`. Fonte Outfit. O cliente pediu para não trocar a paleta.
- App do cliente: saudação com avatar, dias em cápsulas, cartão de destaque do dia, categorias em ícones, atividades em cartões com foto, menu fixo Aulas / Carteira / Perfil (termo, turma, professores, avisos, instalar e sair ficam no Perfil).
- Painel dos professores no mesmo padrão; verde vivo só nas aulas do professor escolhido. Ícones próprios em `icones.js` (não usar imagens ou ícones de terceiros).

## Vendas da Ingresse ao vivo (`supabase/19` e `20`)
- A cada 30 segundos o pg_cron (`ingresse-api`) chama a função `ingresse-sync`, que lê na API Partner Reports os pedidos novos ou alterados e grava em `ingresse_pedidos` (sem documento, telefone ou nascimento).
- Em seguida `ingresse_sincronizar()` deixa `ingressos` igual ao resultado de `ingresse_alvo()`: compra vale para quem comprou, cortesia vale para quem recebeu, cancelado ou reembolsado sai. Linhas `origem = 'manual'` não são tocadas.
- Trava: se o total cair mais de 10% ou mais de 25 linhas forem sair, nada é aplicado e o motivo fica em `ingresse_api_estado.ultimo_erro`. Mudanças ficam em `sync_log`.
- Cada clique em Entrar no app chama `acesso_atualizar()` (`supabase/22`), que pede uma leitura na hora (no máximo uma a cada 10 s). Se o e-mail ainda não está na base, o app espera a leitura e tenta de novo. O e-mail digitado nunca é cadastrado sem ingresso.
- Chaves nos Secrets `INGRESSE_CLIENT_ID` e `INGRESSE_CLIENT_SECRET` (nunca no código).
- O webhook (`ingresse-webhook`) guarda o aviso em `webhook_ingresse` e, se a assinatura for válida, dispara a leitura da API na hora (`supabase/21`); não mexe direto em `ingressos`. A cada hora todos os pedidos são relidos. A regra de tipos fica em `ingresse_tipo` e `importar_mailing`: mude nos dois.


## Agendamento (24/12, noite)
- Aulas abre em "Por horário" (quadro) com foto do professor; "Por atividade" mostra os cartões. Um toque em + reserva quando há uma pessoa e não há opção a escolher (com "Desfazer"); senão abre a escolha.
- Ingressos aparecem como emoji (🎟️ livre, ✅ usado). Carteira com contador no topo.
- Perfil: nome, foto da galeria (miniatura de 192 px) e Instagram, visíveis só se a pessoa salvar. Depende de `supabase/22-atualiza-ao-entrar.sql`.
- `config.js > PROGRAMACAO`: itens da planilha ainda sem reserva (capoeira, trekking, torneios, academia (abre com supabase/33), sunsets, 31/12 livre). Some sozinho quando a aula é mostrada no painel.

## Desenho atual (24/12, referência Luma no Behance)
- Telas: Início (claro), Programa (cartões com luz por atividade, ou horários), tela da atividade, Minha agenda, Carteira; Perfil pelo avatar. Fonte Urbanist. Cores de Paraty (preto de mata, papel, areia).
- A arte dos cartões é SVG gerado em `arte()`; não há imagens novas.

- Miniaturas usam as fotos de `fotos/` com a cor da arte; capa do dia abre ao tocar na foto do Início (`config.js > ATRACOES`).
- `supabase/23-capoeira-e-termo.sql`: Roda de Capoeira (25 vagas) e termo versão 2. O texto do termo fica em `index.html > TERMOS`; mudou o texto, suba `config.termos_versao`.

## Entrada com cadastro (25/12, pedido do cliente)
- 25/12 12:14: o cliente pediu de volta a entrada SÓ COM E-MAIL (`cliente_entrar_email`). A entrada com nome/WhatsApp (`cliente_entrar_cadastro`, supabase/27) e a tela de cadastro das pessoas ficam guardadas: `CADASTRO_NA_ENTRADA = false` em index.html.
- Mesmo WhatsApp entra no próprio cadastro; WhatsApp novo ocupa o primeiro "Ingresso N"; todos ocupados = CADASTROS_COMPLETOS.
- Com mais de um ingresso, `cadastrarGrupo()` abre logo depois da entrada: "O seu e-mail consta acesso para X pessoas..." (nome + WhatsApp de cada). Volta a aparecer enquanto faltar alguém.

## Painel dos professores (25/12)
- `professor.html` refeito no padrão do app: dia, professor, horários, vagas e, com o código da equipe, nomes de quem reservou.
- Nomes vêm de `professor_nomes` (`supabase/28`). O código fica só no banco (`professor_senha`), nunca no repositório.
