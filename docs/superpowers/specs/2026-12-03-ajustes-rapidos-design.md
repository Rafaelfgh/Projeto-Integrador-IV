# Ajustes rápidos (lista de ideias de 03/12) — design curto

Aprovado pelo Davi em 03/12/2026. Só na branch `teste/melhorias` (testar antes de levar ao site oficial).
Banco compartilhado com o site no ar: mudanças só aditivas.

Ordem combinada da lista de ideias: (1) estes ajustes rápidos → (2) enquetes, mudanças, convidados
(um de cada vez, com conversa própria) → (3) 2FA do gestor e modo para daltonismo.

## 1. Prévia das fotos anexadas
- Nova Ocorrência e formulário de Avisos: cada anexo aparece como miniatura (imagem) com um X para remover;
  vídeo aparece com quadro e ícone de play. Antes mostrava só nome e tamanho do arquivo.

## 2. Categoria "Geral" no lugar de "Áreas Comuns"
- Categoria nova `geral` ("Geral"); `areas_comuns` fica inativa (some das listas; o banco mantém a linha).
- As ocorrências antigas de `areas_comuns` passam para `geral`.
- Todos os funcionários ativos do condomínio veem as ocorrências "Geral" do mural sem responsável e recebem o
  aviso (normal) quando uma é aberta.
- Especialidade `areas_comuns` dos funcionários é removida (Geral já é de todos).

## 3. Aviso/evento fixado
- Síndico, gestor e Master: botão "Fixar / Desafixar" no card do aviso.
- Fixados no topo com selo "📌 Fixado"; pode haver mais de um (o fixado mais recente primeiro).
- Decisão do Claude (aceita): fixar não muda a validade; quando o aviso expira, sai do topo junto.

## 4. Legibilidade nas caixas de fundo laranja-claro
- Correção do Davi: **o laranja da identidade visual não muda.** O problema é o texto cinza-claro dentro das
  caixas de fundo laranja-claro (ex.: opção selecionada "Área comum do condomínio" na Nova Ocorrência).
- Regra: texto secundário dentro dessas caixas passa a cinza-escuro (#475569, ~7:1 sobre #fff7ed).

## Para a fase 2 (já decidido pelo Davi)
- Mudança: o síndico/Master define o horário permitido para mudanças; o morador escolhe só o dia e vê o aviso
  "mudanças das X às Y".
