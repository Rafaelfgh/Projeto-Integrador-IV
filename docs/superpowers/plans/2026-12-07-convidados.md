# Convidados liberados por 24 h — plano

> Execução nativa (superpowers:executing-plans).

**Goal:** morador libera listas de convidados por 24 h; a portaria confere as liberações válidas por apartamento.
**Spec:** docs/superpowers/specs/2026-12-07-convidados-design.md

## Global Constraints
- Só `teste/melhorias`; migrações aditivas; `get_project_url` antes de aplicar; testes SQL em DO terminando em 'OK'.
- Lint/test/build verdes.

## Review Focus
1. Morador lendo liberações/CPFs de outro apartamento pela API → nada.
2. Porteiro (ou gestão) lendo liberação vencida ou cancelada → nada; porteiro de outro condomínio → nada.
3. Funcionário que não é porteiro → não vê as liberações.
4. Adicionar convidados a liberação vencida/cancelada ou de outro apartamento → recusado.
5. CPF inválido, nome vazio/palavrão, lista vazia ou acima de 50 → recusado (tela e banco).

### Task 1: Banco
- `20261207140000_convidados.sql`: `private.is_porteiro(cond)`; tabelas `liberacoes` (condominio, morador, bloco, apartamento
  no padrão, criada_em, expira_em = criada + 24 h, cancelada_em) e `liberacao_convidados` (liberacao, nome, cpf);
  RLS de leitura (unidade; gestão/porteiro só válidas); `criar_liberacao(p_convidados jsonb) returns bigint`,
  `adicionar_convidados(p_liberacao bigint, p_convidados jsonb)`, `cancelar_liberacao(p_id bigint)`;
  `private.apagar_cpfs_convidados()` + tarefa diária no pg_cron.
- Teste `supabase/testes/convidados.sql`.

### Task 2: Regras da tela
- `utils/convidados.js`: `cpfValido`, `validarConvidados(lista) => string|null`, `textoVencimento(expira, agora)`. Testes.

### Task 3: Telas
- `pages/ConvidadosMorador.jsx` (/convidados; morador e síndico morador): nova liberação, adicionar, cancelar.
- `pages/ConvidadosPortaria.jsx` (/portaria/convidados; porteiro, SINDICO, MASTER): filtro Bloco→Andar→Apto, cartões, "Ver lista".
- Menu e rotas.

### Task 4: Verificação
- Revisão final, push, CI, prévia, lista de testes.
