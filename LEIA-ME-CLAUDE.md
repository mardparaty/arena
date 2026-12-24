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
  - Avulso DD/12: festa com retirada de pulseira no mesmo pedido.
  - Pacote diário com festa no mesmo e-mail: vale o dia da festa.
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

## Visual dos painéis (23/12)
- App do cliente e painel dos professores usam a mesma linguagem: cores de Paraty (mata `#0B3A33`, areia dourada `#F0D6A0`, cal `#FAF8F3`; o cliente pediu para não trocar a paleta) e fonte Outfit; capa com a foto do dia e o tema em letra grande, blocos de categoria com ícone, lista de atividades com foto pequena e linha tracejada. Verde só nas aulas do professor escolhido. Ícones próprios em `icones.js` (não usar imagens ou ícones de terceiros).
- **Minha carteira:** um ingresso por dia com acesso (`ingressoDoDia`, paisagens em `FOTO_DIA`). O campo do Termo de uso (`campoTermo`) fica no topo da agenda enquanto pendente e mostra "aceito" depois do clique.
- **Ingressos do dia:** `jogo()` mostra 3, 2, 1; cada aula reservada carimba um como Usado. **Turma:** `turma()` desenha as vagas e lista nome e Instagram só de quem tocou em "Aparecer na turma" (`cliente_turmas` e `cliente_perfil`, em `supabase/22`); sem essas funções no banco o app mostra só as vagas.
- As fotos ficam em `fotos/` e vieram de mardparaty.com.br. O vínculo atividade → foto é a lista `FOTOS` em `index.html` e em `professor.html` (mude nos dois).
- Tema de cada dia (`TEMAS`) e a frase de cada atividade (`EXPLICA`) ficam em `config.js`. Logo da Bodytech: `bodytech.png` (site oficial). Ao mudar `config.js`, suba o número em `config.js?v=` nas duas páginas.

## Vendas da Ingresse ao vivo (`supabase/19` e `20`)
- A cada 30 segundos o pg_cron (`ingresse-api`) chama a função `ingresse-sync`, que lê na API Partner Reports os pedidos novos ou alterados e grava em `ingresse_pedidos` (sem documento, telefone ou nascimento).
- Em seguida `ingresse_sincronizar()` deixa `ingressos` igual ao resultado de `ingresse_alvo()`: compra vale para quem comprou, cortesia vale para quem recebeu, cancelado ou reembolsado sai. Linhas `origem = 'manual'` não são tocadas.
- Trava: se o total cair mais de 10% ou mais de 25 linhas forem sair, nada é aplicado e o motivo fica em `ingresse_api_estado.ultimo_erro`. Mudanças ficam em `sync_log`.
- Cada clique em Entrar no app chama `acesso_atualizar()` (`supabase/22`), que pede uma leitura na hora (no máximo uma a cada 10 s). Se o e-mail ainda não está na base, o app espera a leitura e tenta de novo. O e-mail digitado nunca é cadastrado sem ingresso.
- Chaves nos Secrets `INGRESSE_CLIENT_ID` e `INGRESSE_CLIENT_SECRET` (nunca no código).
- O webhook (`ingresse-webhook`) guarda o aviso em `webhook_ingresse` e, se a assinatura for válida, dispara a leitura da API na hora (`supabase/21`); não mexe direto em `ingressos`. A cada hora todos os pedidos são relidos. A regra de tipos fica em `ingresse_tipo` e `importar_mailing`: mude nos dois.

