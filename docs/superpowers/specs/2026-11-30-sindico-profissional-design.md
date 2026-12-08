# Gestor de condomínios, aba Administração e ocorrência urgente — design

Data: 30/11/2026 · Projeto: Habitare (Portal do Morador) · **Aprovado pelo Davi em 30/11/2026**

## Por quê
Existem **síndicos profissionais** — aqui chamados de **Gestor de condomínios** —, que não moram no prédio e administram vários condomínios ao mesmo tempo. Hoje o Habitare só conhece o síndico **morador promovido**. Para vender o sistema a condomínios com gestor profissional (e a quem os representa), ele precisa existir como perfil próprio, com uma **central** que resume todos os condomínios dele.

Junto: as telas de gestão (síndico, blocos, dependências, funcionários) vão para **um lugar só**, a aba **Administração** — o síndico "toma conta de tudo" (conversa do Davi com quem é do ramo) — e a **ocorrência urgente** dá ao síndico e à equipe um jeito de destacar o que não pode esperar.

## Restrição que manda em tudo
- **Fica só na branch `teste/melhorias`.** A `main` e o site oficial (habitare-six.vercel.app) continuam sendo a versão da apresentação na faculdade: **nada de PR para a `main` nem publicação no site oficial** até o Davi mandar. Testes por prévia da Vercel.
- **O banco (Supabase) é um só, o de produção.** Toda mudança no banco tem de ser **aditiva e compatível**: o site e o app que estão no ar continuam funcionando sem mudança (ex.: `Gestao_Sindicos.morador_id` continua existindo e sendo gravado pelo site atual).
- Repositório público: nenhum dado pessoal nos arquivos. CI (lint, testes, build) verde. App Android só em versão nova quando o Davi mandar.

## Ordem de construção
1. **Ocorrência urgente** (pequeno; base para a central).
2. **Gestor de condomínios + aba Administração + Central do gestor.**
3. *(Projeto separado, depois)* Condomínio identificado por **CNPJ** e papel do Master — ver pesquisa de 30/11: CNPJ obrigatório, mas o condomínio é "ente despersonalizado" representado pelo síndico; recomendação foi identificar o condomínio pelo CNPJ sem conta de login compartilhada.

---

## Parte 1 — Ocorrência urgente
- Depois de criada, o **síndico** (morador ou gestor) e os **funcionários** podem **marcar e desmarcar** uma ocorrência como **urgente**. O **morador não marca**, só vê.
- Ocorrência urgente ganha **etiqueta vermelha "Urgente"** no cartão e **aparece primeiro** nas listas (mural, telas da gestão, tarefas do funcionário).
- Quando um **funcionário** marca como urgente, os gestores do condomínio recebem **aviso** (notificação urgente, também no celular).
- Banco: colunas novas em `Ocorrencias` (`urgente`, `urgente_em`, `urgente_por`, `urgente_por_nome`), gravadas por uma função (`marcar_urgente`) que confere quem pode; contagem de urgentes nos contadores da gestão.

## Parte 2 — Gestor de condomínios e aba Administração
### Objetivos
1. **Perfil de Gestor de condomínios**: conta própria com nome, **@ único** escolhido por ele, foto, telefone e e-mail — um perfil profissional.
2. Ele **gere vários condomínios** e escolhe qual no **seletor do topo (à direita, ao lado do sino)**; trocar recarrega a página com os dados do condomínio escolhido; a escolha fica lembrada no aparelho.
3. Tem as funções de **gestão** do síndico, mas **não** as de morador (não abre ocorrência, não reserva, não tem encomendas, não reclama).
4. **Central do gestor** (tela inicial dele, seção própria "Minha gestão" no menu, **não presa a um condomínio**): um cartão por condomínio com **Em análise · Pessoais · Abertas +2 dias · Em andamento +2 dias · Urgentes**. Tocar em **Abrir** ou num número escolhe o condomínio e leva à lista correspondente.
5. Aba **Administração** (Master e síndico), subtelas **Síndico · Blocos · Dependências · Funcionários**:
   - **Síndico**: mostra o síndico atual (ou "Este condomínio está sem síndico"). O **Master** revoga e nomeia — um **morador** (filtro Bloco → Andar → Apartamento → escolher na lista) **ou** um **gestor** (busca pelo @, mostrando nome, foto, telefone e e-mail para conferir antes de confirmar). Para o **síndico**, a subtela é só leitura.
   - **Blocos, Dependências, Funcionários**: o **síndico agora pode tudo que o Master podia** (criar/apagar blocos e dependências, cadastrar/remover funcionários, porteiro). Essas três saem do menu e passam a morar aqui.
6. Continua **um síndico por condomínio**: só nomeia quando não há síndico (para trocar, revoga antes).

### Fora do escopo
- Master **pesquisar/descobrir** gestores (vitrine) — em `CLAUDE/Ideias.md`.
- Dois síndicos ao mesmo tempo; login do gestor pelo Google; app de iPhone; cobrança/contrato.

### Anti-objetivos
- O gestor aparecer como **morador** (Gestão de Moradores, contagens, avisos de encomenda).
- O gestor **ver dados de um condomínio que não é dele** (pelo seletor ou pela URL) — a regra vale no banco.
- Quebrar o site/app no ar ou o síndico morador atual (Riviera: teste1 e contas de revisão do Google).

### Abordagens (escolhida: A)
- **A. Síndico "de qualquer tipo" (escolhida).** `Gestao_Sindicos` ganha `sindico_id` (qualquer conta) e `tipo` (`morador` | `profissional`); tabela nova `sindicos_profissionais` com o perfil. As funções passam a ler `sindico_id`.
- **B. Coluna extra só para o gestor** ao lado de `morador_id` — mesmo trabalho, duas colunas para a mesma coisa.
- **C. "Morador de mentira"** — descartada (anti-objetivo).

### Banco (decidido)
- **`sindicos_profissionais`**: `id` (= conta), `nome`, `usuario` (o @: minúsculas, letras/números/`.`/`_`, 3–30, único), `telefone`, `email`, `foto`, `criado_em`. O próprio gestor edita o seu.
- **`Gestao_Sindicos`**: + `sindico_id` e `tipo`. **`morador_id` continua** (o site no ar grava por ele); um gatilho preenche `sindico_id` a partir de `morador_id` quando vier vazio. Continua "um ativo por condomínio".
- **Ajustados para ler `sindico_id`/aceitar o gestor**: `private.is_sindico`, `private.is_membro`, `private.papel_usuario`, `private.gestores_para_notificar`, `public.meu_perfil`, `public.enviar_recado`, `private.tg_recado_resposta_criada`, `private.tg_reclamacao_criada`, gatilhos de nomeação e de encerrar recados, políticas da tabela de síndicos e a Edge Function `gerenciar-funcionario`.
- **Síndico com poder de Master** em blocos, dependências e funcionários: políticas/funções passam de `is_master` para `is_gestor` (Master ou síndico).
- **Cadastro**: gatilho de criação de conta aceita `tipo = 'sindico_profissional'`.
- **Funções novas**: `buscar_sindico_profissional(@)`, `nomear_sindico(...)`, `revogar_sindico(...)` (só Master), `central_do_gestor()` (contagens por condomínio do gestor logado).
- **`meu_perfil`** do gestor: papel `SINDICO`, marcação `profissional`, lista dos condomínios em que é síndico ativo.

### Telas (decidido)
- **Cadastro de gestor de condomínios** (link no login): nome, @ (avisa se já existe), e-mail, senha + confirmação, telefone, foto.
- **Perfil**: o gestor edita nome, @, telefone e foto.
- **Gestor sem condomínio**: tela de espera mostrando o @ para passar ao condomínio.
- **Menu do gestor**: "Minha gestão → Central" no topo; abaixo, só os itens de gestão do condomínio escolhido.
- **Administração** (`/administracao`) com as 4 subtelas.

### Decisões do Claude (aprovadas pelo Davi em 30/11)
- Nomear/revogar síndico **sai da Gestão de Moradores** (fica só na Administração).
- Gestor entra com **e-mail e senha**.
- Trocar de condomínio **recarrega a página inteira**.
- Conta de gestor **não precisa de aprovação** da Equipe Habitare.
