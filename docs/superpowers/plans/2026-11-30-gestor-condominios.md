# Ocorrência urgente + Gestor de condomínios — Plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ocorrência marcada como urgente pelo síndico/funcionários; perfil Gestor de condomínios (síndico profissional multi-condomínio) com seletor no topo, Central do gestor e aba Administração centralizando Síndico · Blocos · Dependências · Funcionários.

**Architecture:** Banco primeiro (migrações aditivas no Supabase de produção, testadas com blocos `DO … raise exception` que desfazem tudo), depois telas React. O condomínio "atual" continua vindo de `currentUser.condominio_id`; para o gestor ele vem da escolha no seletor (guardada no aparelho) e a troca recarrega a página. A segurança por condomínio fica no banco (`private.is_sindico(cond)` com `sindico_id`).

**Tech Stack:** React 19 + Vite 7, Supabase (Postgres/RLS, Storage, Edge Functions Deno), Vitest, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-11-30-sindico-profissional-design.md`

## Global Constraints
- Branch **`teste/melhorias`** apenas. Nada de PR para `main` nem `vercel deploy --prod`. Prévia: `npx vercel pull --yes --environment=preview && npx vercel build && npx vercel deploy --prebuilt --yes` (em `Projeto/frontend`).
- Banco **compartilhado com o site no ar**: migrações só aditivas. `Gestao_Sindicos.morador_id` continua existindo e aceitando inserts do site atual. Funções existentes mantêm nome e assinatura (versões novas ganham nome novo ou parâmetro opcional).
- Antes de aplicar migração: `get_project_url` = `https://jriqexuopvbsomzvhbgj.supabase.co`. Antes de reescrever uma função existente, ler a definição atual com `select pg_get_functiondef('<schema.nome>'::regproc)` (as migrações locais podem estar desatualizadas).
- Nome na tela: **"Gestor de condomínios"** (nunca "síndico profissional"). No banco o tipo é `profissional`.
- @ do gestor: minúsculas, `[a-z0-9._]`, 3–30 caracteres, único; exibido como `@usuario`.
- Repo público: nada de e-mails/dados pessoais nos arquivos (testes usam UUIDs já documentados em `CLAUDE/CLAUDE.md`, fora do git, só em `execute_sql`).
- CI verde a cada push (`npm run lint`, `npm test`, `npm run build` em `Projeto/frontend`).

## Review Focus
1. **Gestor troca de condomínio para um que não é dele** (editando o valor guardado ou a URL) → as telas vêm vazias/recusadas pelo banco e o seletor volta para o primeiro condomínio válido. Teste: Task 3 (SQL) e Task 6 (`escolherCondominio`).
2. **Site no ar nomeando síndico pelo jeito antigo** (`insert {morador_id, condominio_id, ativo}`) → continua funcionando e `sindico_id` é preenchido. Teste: Task 3.
3. **@ digitado com maiúscula, espaço ou "@" na frente**, ou igual a um existente com outra caixa → normalizado e recusado como duplicado. Teste: Task 7 (`normalizarUsuario`) e Task 4 (SQL).
4. **Gestor sem nenhum condomínio, ou revogado enquanto está logado** → tela de espera com o @; sem erro de tela branca. Teste: Task 6.
5. **Morador (ou funcionário de outro condomínio) tentando marcar urgente pela API** → recusado. Teste: Task 1.

---

## Parte 1 — Ocorrência urgente

### Task 1: Banco — marcar urgente
**Files:**
- Create: `Projeto/supabase/migrations/20261130120000_ocorrencia_urgente.sql`
- Create: `Projeto/supabase/testes/urgente.sql` (bloco `DO` com asserts que termina em `raise exception 'OK'`)

**Interfaces — Produces:**
- Colunas em `public."Ocorrencias"`: `urgente boolean not null default false`, `urgente_em timestamptz`, `urgente_por uuid`, `urgente_por_nome text`.
- `public.marcar_urgente(p_ocorrencia_id bigint, p_urgente boolean) returns void` (security definer): permitido se `private.is_gestor(cond)` ou funcionário ativo do condomínio da ocorrência; recusa ocorrência `Resolvida`. Ao marcar por **funcionário**, notifica `private.gestores_para_notificar(cond)` com tipo `OCORRENCIA_URGENTE`, prioridade `urgente`, referência `ocorrencia`.
- Guarda de colunas: moradores não alteram `urgente*` por `update` direto (estender o gatilho de guarda existente de Ocorrencias).

- [ ] **Step 1:** Escrever `testes/urgente.sql`: (a) síndico teste1 marca → `urgente=true`, `urgente_por_nome` preenchido; (b) funcionário do condomínio 4 marca → 1 notificação `OCORRENCIA_URGENTE` para o síndico; (c) morador teste2 chama `marcar_urgente` → erro; (d) morador faz `update Ocorrencias set urgente=true` → linha não muda; (e) ocorrência `Resolvida` → erro.
- [ ] **Step 2:** Rodar o teste via `execute_sql` → falha (função não existe).
- [ ] **Step 3:** Escrever e aplicar a migração (`apply_migration` nome `ocorrencia_urgente`).
- [ ] **Step 4:** Rodar o teste → termina com `OK` (e nada gravado).
- [ ] **Step 5:** Commit `feat(banco): ocorrência urgente (marcar/desmarcar, aviso aos gestores)`.

### Task 2: Telas — etiqueta, ordem e botão
**Files:**
- Modify: `Projeto/frontend/src/utils/statusOcorrencia.js` (+ `urgentesPrimeiro`)
- Create: `Projeto/frontend/src/components/EtiquetaUrgente.jsx`
- Modify: `pages/FeedOcorrencias.jsx`, `pages/OcorrenciasGestao.jsx`, `pages/PainelFuncionario.jsx`, `components/GerenciarOcorrencia.jsx`, `styles/habitare.css`
- Test: `src/utils/regras.test.js`

**Interfaces — Produces:** `urgentesPrimeiro(lista: Array<{urgente?: boolean}>) => Array` (estável: mantém a ordem original dentro de cada grupo); `<EtiquetaUrgente />` (pílula vermelha "Urgente" com selo `st-aberta`); `<BotaoUrgente ocorrencia onMudou />` no mesmo arquivo, chama `supabase.rpc('marcar_urgente', …)`.

- [ ] **Step 1:** Teste `urgentesPrimeiro`: `[{id:1},{id:2,urgente:true},{id:3},{id:4,urgente:true}]` → ids `[2,4,1,3]`; lista vazia → `[]`.
- [ ] **Step 2:** `npm test` → falha.
- [ ] **Step 3:** Implementar; aplicar a ordenação nas listas das 3 páginas; etiqueta no cabeçalho do cartão (mural, gestão, tarefas do funcionário); `BotaoUrgente` no drawer Gerenciar (síndico/master) e no cartão de tarefa do funcionário; esconder para morador.
- [ ] **Step 4:** `npm run lint && npm test && npm run build` → tudo verde.
- [ ] **Step 5:** Commit `feat: ocorrência urgente nas telas (etiqueta, aparece primeiro, botão para síndico e funcionário)`.

---

## Parte 2 — Gestor de condomínios

### Task 3: Banco — gestor como síndico (base, compatível)
**Files:**
- Create: `Projeto/supabase/migrations/20261130130000_gestor_condominios_base.sql`
- Create: `Projeto/supabase/testes/gestor_base.sql`

**Interfaces — Produces:**
- Tabela `public.sindicos_profissionais(id uuid pk → auth.users on delete cascade, nome text, usuario text unique check (usuario ~ '^[a-z0-9._]{3,30}$'), telefone text, email text, foto text, criado_em timestamptz default now())`; RLS: dono lê/edita o seu; Master/síndico lê os gestores dos seus condomínios.
- `Gestao_Sindicos`: + `sindico_id uuid`, `tipo text not null default 'morador' check (tipo in ('morador','profissional'))`; backfill `sindico_id = morador_id`; gatilho `before insert or update` preenche `sindico_id` com `morador_id` quando nulo; `morador_id` passa a aceitar nulo (gestor).
- Reescritas (mesmo nome/assinatura) lendo `sindico_id`: `private.is_sindico(cond)` (morador ativo **ou** gestor), `private.is_membro(cond)` (+ `is_sindico`), `private.papel_usuario`, `private.gestores_para_notificar`, `public.enviar_recado`, `private.tg_recado_resposta_criada`, `private.tg_reclamacao_criada`, gatilhos de nomeação/encerrar recados, políticas `gestao_sindicos_*`.
- `public.meu_perfil()`: para quem está em `sindicos_profissionais` devolve `papel 'SINDICO'`, `profissional true`, `usuario`, `foto`, `condominios: [{id, nome}]` (síndico ativo, condomínio `ATIVO`), `condominio_id` = primeiro da lista ou `null`.
- Cadastro: `private.tg_novo_usuario` aceita `raw_user_meta_data.tipo = 'sindico_profissional'` → cria a linha em `sindicos_profissionais`.
- Storage: bucket `gestores` (público para leitura, escrita só do dono em `<uid>/…`).

- [ ] **Step 1:** Escrever `testes/gestor_base.sql`: (a) insert antigo `{morador_id, condominio_id, ativo}` preenche `sindico_id`; (b) teste1 continua `is_sindico(4)`; (c) criar gestor fictício (auth.users + perfil) e nomeá-lo no condomínio 12 → `is_sindico(12)` true e `is_sindico(4)` false; (d) como gestor, `select count(*) from "Ocorrencias" where condominio_id = 4` = 0; (e) `meu_perfil()` do gestor traz `profissional` e 1 condomínio; (f) gestor sem condomínio → `condominios: []`, `condominio_id null`.
- [ ] **Step 2:** Rodar → falha.
- [ ] **Step 3:** Ler definições atuais (`pg_get_functiondef`), escrever e aplicar a migração.
- [ ] **Step 4:** Rodar o teste → `OK`. Conferir advisors de segurança (sem tabela nova sem RLS).
- [ ] **Step 5:** Commit `feat(banco): gestor de condomínios como síndico (sindico_id, perfil, meu_perfil), compatível com o site atual`.

### Task 4: Banco — administração, central e poderes do síndico
**Files:**
- Create: `Projeto/supabase/migrations/20261130140000_gestor_administracao.sql`
- Modify: `Projeto/supabase/functions/gerenciar-funcionario/index.ts` (permissão por `sindico_id`; gestor não precisa ser morador)
- Create: `Projeto/supabase/testes/gestor_admin.sql`

**Interfaces — Produces:**
- `public.buscar_sindico_profissional(p_usuario text) returns jsonb` — só Master ou síndico; normaliza (minúsculas, sem `@`/espaços); devolve `{id, nome, usuario, foto, telefone, email}` ou `null`.
- `public.nomear_sindico(p_condominio bigint, p_morador_id uuid default null, p_usuario text default null) returns void` — só Master; exatamente um dos dois; erro `hint 'ja_tem_sindico'` se já houver ativo; morador tem de ser ativo do condomínio.
- `public.revogar_sindico(p_condominio bigint) returns void` — só Master.
- `public.contadores_do_condominio(p_condominio bigint) returns jsonb` — mesmas chaves do `contadores_gestao()` atual **+ `urgentes`** (não resolvidas), filtradas pelo condomínio; só gestor/master daquele condomínio.
- `public.central_do_gestor() returns jsonb` — `[{id, nome, analise, pessoais, abertas_paradas, andamento_parados, urgentes}]` dos condomínios em que o usuário é síndico ativo.
- Políticas/funções de `blocos`, `dependencias` (e funções `remover_dependencia` etc.) passam de `is_master` para `is_gestor`; `contadores_gestao()` e `recados_nao_lidos()` antigos ficam como estão.

- [ ] **Step 1:** `testes/gestor_admin.sql`: busca com `'@Gestor.Teste '` acha o perfil; nomear quando já há síndico → `ja_tem_sindico`; revogar + nomear gestor funciona; síndico (não master) insere bloco → ok, morador → recusado; `central_do_gestor()` devolve 1 item com `urgentes` correto; `contadores_do_condominio(4)` chamado pelo gestor de outro condomínio → erro.
- [ ] **Step 2:** Rodar → falha.
- [ ] **Step 3:** Aplicar a migração; implantar a Edge Function.
- [ ] **Step 4:** Rodar → `OK`.
- [ ] **Step 5:** Commit `feat(banco): nomear/revogar síndico, busca de gestor, central e síndico com poderes de administração`.

### Task 5: Cadastro e perfil do gestor
**Files:**
- Create: `Projeto/frontend/src/utils/gestor.js`, `pages/CadastroGestor.jsx`
- Modify: `App.jsx` (rota pública `/cadastro-gestor`), `pages/Login.jsx` (link "Sou gestor de condomínios"), `pages/Perfil.jsx` (campos do gestor), `services/perfilService.js`
- Test: `src/utils/regras.test.js`

**Interfaces — Produces:** `normalizarUsuario(texto: string) => string` (minúsculas, tira `@`, espaços e acentos, remove o que não for `[a-z0-9._]`, corta em 30); `usuarioValido(u: string) => boolean` (regex da constraint); `perfilParaUsuario` ganha `profissional: boolean`, `usuario: string`, `condominios: Array<{id, nome}>`.

- [ ] **Step 1:** Testes: `normalizarUsuario(' @Carlos.Síndico ')` → `'carlos.sindico'`; `usuarioValido('ab')` false; `usuarioValido('carlos_s.2')` true; `usuarioValido('carlos-s')` false.
- [ ] **Step 2:** `npm test` → falha.
- [ ] **Step 3:** Implementar; `CadastroGestor` no padrão visual de `CadastroMorador`: nome, @ (normalizado enquanto digita), e-mail, senha + confirmação, telefone, foto (`fotoRetrato` → bucket `gestores`, enviada depois do primeiro login). `signUp` com `data: { tipo: 'sindico_profissional', nome, usuario, telefone }`. @ repetido: o anônimo não enxerga a tabela, então o aviso vem do erro de unicidade no envio → mensagem "Esse @ já está em uso. Escolha outro."
- [ ] **Step 4:** Lint/test/build verdes.
- [ ] **Step 5:** Commit `feat: cadastro e perfil do gestor de condomínios`.

### Task 6: Condomínio escolhido, seletor, menu e tela de espera
**Files:**
- Modify: `contexts/AuthContext.jsx`, `components/NotificationMenu.jsx` (seletor à esquerda do sino), `components/Sidebar.jsx`, `components/ProtectedRoute.jsx`
- Create: `components/SeletorCondominio.jsx`, `pages/GestorSemCondominio.jsx`; função em `utils/gestor.js`
- Test: `src/utils/regras.test.js`

**Interfaces — Produces:** `escolherCondominio(lista: Array<{id}>, salvo: number|null) => number|null` (salvo se estiver na lista; senão o primeiro; lista vazia → null); chave do aparelho `habitare:condominio-gestor`; `trocarCondominio(id: number): void` no `useAuth()` (grava e recarrega `/central`). Para o gestor, `currentUser.condominio_id` = `escolherCondominio(...)`.

- [ ] **Step 1:** Testes: `escolherCondominio([{id:4},{id:12}], 12)` → 12; `(…, 99)` → 4; `([], 4)` → null.
- [ ] **Step 2:** `npm test` → falha.
- [ ] **Step 3:** Implementar; menu do gestor: seção "Minha gestão → Central" no topo, abaixo só itens de gestão (sem Minhas Solicitações, Reservas, Minhas Encomendas, Nova Ocorrência, Nova Reclamação); barra de baixo do gestor: Central, Painel, Mural, Recados; página inicial do gestor = `/central`; sem condomínio → `GestorSemCondominio` (mostra `@usuario` e explica como o condomínio o adiciona). Telas da gestão passam a usar `contadores_do_condominio(currentUser.condominio_id)` em `hooks/useContadoresGestao.js`.
- [ ] **Step 4:** Lint/test/build verdes.
- [ ] **Step 5:** Commit `feat: seletor de condomínio, menu e tela de espera do gestor`.

### Task 7: Central do gestor
**Files:**
- Create: `pages/CentralGestor.jsx` (rota `/central`, só gestor); função em `utils/gestor.js`
- Modify: `App.jsx`
- Test: `src/utils/regras.test.js`

**Interfaces — Consumes:** `central_do_gestor()`, `trocarCondominio(id)`. **Produces:** `rotaDaContagem(chave) => string` com `analise→'/ocorrencias-analise'`, `pessoais→'/ocorrencias-pessoais'`, `abertas_paradas→'/abertas-prolongadas'`, `andamento_parados→'/andamento-prolongado'`, `urgentes→'/painel'`.

- [ ] **Step 1:** Teste de `rotaDaContagem` para as 5 chaves e chave desconhecida → `'/painel'`.
- [ ] **Step 2:** `npm test` → falha.
- [ ] **Step 3:** Implementar: um cartão-placa por condomínio com as 5 contagens (números em vermelho quando > 0) e botão "Abrir"; tocar num número troca o condomínio e vai para `rotaDaContagem`.
- [ ] **Step 4:** Lint/test/build verdes.
- [ ] **Step 5:** Commit `feat: central do gestor com os condomínios dele`.

### Task 8: Aba Administração
**Files:**
- Create: `pages/Administracao.jsx` (subtela Síndico, rota `/administracao`), `components/AbasAdministracao.jsx`
- Modify: `pages/BlocosCondominio.jsx`, `pages/DependenciasCondominio.jsx`, `pages/GestaoFuncionarios.jsx` (abas no topo; `ehMaster` → `podeAdministrar` = Master ou síndico), `pages/PainelMaster.jsx` (tirar nomear/revogar síndico da Gestão de Moradores; o cartão "Síndico atual" vira link para a Administração), `App.jsx` (rotas `/blocos`, `/dependencias`, `/funcionarios`, `/administracao` para SINDICO e MASTER), `components/Sidebar.jsx` (um item "Administração" no lugar de Blocos/Dependências/Gestão de Funcionários)

**Interfaces — Consumes:** `buscar_sindico_profissional`, `nomear_sindico`, `revogar_sindico`, `SeletorUnidade`. **Produces:** `<AbasAdministracao ativa="sindico|blocos|dependencias|funcionarios" />`.

- [ ] **Step 1:** Subtela Síndico: cartão do síndico atual (morador: unidade; gestor: foto, `@usuario`, telefone) ou "Este condomínio está sem síndico"; Master: Revogar (Janela de confirmação) e Nomear com escolha Morador (Bloco → Andar → Apto → lista de moradores ativos → Nomear) ou Gestor (campo @ → Buscar → cartão com nome, foto, telefone, e-mail → Confirmar). Síndico: só leitura. Erro `ja_tem_sindico` vira mensagem clara.
- [ ] **Step 2:** Abas e permissões nas 3 páginas existentes; menu e rotas.
- [ ] **Step 3:** Lint/test/build verdes.
- [ ] **Step 4:** Commit `feat: aba Administração (síndico, blocos, dependências, funcionários)`.

### Task 9: Verificação e entrega para teste
- [ ] **Step 1:** CI local (`npm run lint && npm test && npm run build`) e push na `teste/melhorias` → CI do GitHub verde.
- [ ] **Step 2:** Prévia na Vercel (comando das Global Constraints) e confirmar que a tela de login abre.
- [ ] **Step 3:** Conferir que **o site oficial não mudou** (mesmo `assets/index-*.js` de antes) e que a nomeação de síndico pelo site oficial continua funcionando (Task 3 Step 1a).
- [ ] **Step 4:** Mandar ao Davi a lista de testes por perfil (Master, síndico morador, gestor com 2 condomínios, funcionário, morador) e atualizar `CLAUDE/Pendencias.md`.
