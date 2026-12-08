# Ajustes rápidos — plano

> Execução nativa (superpowers:executing-plans), como no plano do gestor.

**Goal:** prévia das fotos, categoria "Geral", aviso fixado e legibilidade das caixas laranja-claro.
**Spec:** docs/superpowers/specs/2026-12-03-ajustes-rapidos-design.md

## Global Constraints
- Só `teste/melhorias`; nada de `vercel --prod` nem PR para a main.
- Banco compartilhado: migrações aditivas (categoria `areas_comuns` fica inativa, não é apagada).
- Antes de aplicar migração: `get_project_url` = jriqexuopvbsomzvhbgj. Testes SQL em blocos DO que terminam em 'OK'.
- `npm run lint && npm test && npm run build` verdes a cada etapa.

## Review Focus
1. Funcionário sem nenhuma especialidade: ainda vê e atende as ocorrências "Geral".
2. Site no ar (main) listando categorias: "Áreas Comuns" some, "Geral" aparece; nada quebra.
3. Aviso fixado que expira: sai do topo e da lista do morador como qualquer aviso expirado.
4. Morador tentando fixar aviso pela API: recusado (só gestão altera avisos).
5. Muitos anexos na Nova Ocorrência: miniaturas não vazam memória (URL liberada ao remover/sair).

### Task 1: Banco — categoria Geral e aviso fixado
- Migração `20261203120000_geral_e_fixado.sql`:
  - `categorias_ocorrencia`: insere `geral` ("Geral", "Qualquer funcionário pode atender", 📋, ordem 7); `areas_comuns` → `ativo=false`.
  - `Ocorrencias.categoria` areas_comuns → geral; apaga especialidade `areas_comuns`.
  - `private.atende_categoria(uid uuid, cat text) returns boolean` = cat = 'geral' ou especialidade.
  - Usar em `ocorrencias_update_funcionario`, `convocar_sindico`, e `tg_ocorrencia_criada` (geral avisa todos os funcionários ativos).
  - `avisos.fixado_em timestamptz` (null = não fixado). Gestão já pode alterar avisos pelo RLS atual.
- Teste `supabase/testes/geral_fixado.sql`: funcionário sem especialidade atualiza ocorrência geral; geral notifica todos os funcionários ativos; areas_comuns inativa; morador não fixa aviso; gestor fixa.

### Task 2: Telas — Geral
- `utils/categorias.js`: `CATEGORIA_GERAL = 'geral'`; `categoriasQueAtende(especialidades) => string[]` (inclui geral, sem repetir); `especialidadesEscolhiveis(categorias) => categorias sem geral`.
- Testes em `regras.test.js`.
- PainelFuncionario usa `categoriasQueAtende`; GestaoFuncionarios lista `especialidadesEscolhiveis`; rótulos/ícones de `geral` em Placa, PainelFuncionario e PainelSindico.

### Task 3: Telas — aviso fixado
- `utils/avisos.js`: `ordenarAvisos(lista) => fixados primeiro (fixado_em desc), depois como já era`. Testes.
- MuralAvisos: selo "📌 Fixado"; botão "Fixar/Desafixar" para gestão (update `fixado_em`).

### Task 4: Telas — prévia das fotos na Nova Ocorrência
- Miniatura (`URL.createObjectURL`) para imagem; vídeo com quadro + ícone de play; X para remover; liberar URL ao remover e ao sair.

### Task 5: Legibilidade nas caixas laranja-claro
- Texto secundário (cinza-claro) dentro de caixas de fundo #fff7ed / #fff1e6 / #ffedd5 passa a #475569. Laranja da marca não muda.

### Task 6: Verificação e entrega
- Lint/test/build, push na teste/melhorias, CI verde, prévia na Vercel, lista de testes ao Davi.
