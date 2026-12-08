# Convidados liberados por 24 h — design

Aprovado pelo Davi em 07/12/2026. Só na `teste/melhorias`. Banco compartilhado: só acréscimos.

## O que é
O morador libera a entrada de convidados (nome + CPF) e a portaria confere na hora.

## Decidido pelo Davi
- **Opção A:** a liberação vale **24 horas a partir do momento em que o morador libera**.
- O morador monta uma **lista**; o porteiro vê **liberações** ("Liberação · Bloco A · Apto 1501"), não pessoa por pessoa,
  e abre a lista. O porteiro filtra por Bloco → Andar → Apto, como nas outras telas.

## Propostas do Claude (aceitas)
- Morador → aba "Convidados": "Nova liberação" (janela com a lista, quantos quiser — limite técnico de 50); cartão de
  cada liberação com quantidade e vencimento; **adicionar convidados** a uma liberação válida (não muda o vencimento);
  **cancelar**. Pode haver mais de uma liberação ativa.
- Portaria (porteiro, síndico/gestor, Master) → aba "Convidados": só as liberações **válidas agora**, as que vencem
  primeiro no topo; "Ver lista" mostra nome e **CPF completo** para conferir o documento.
- Privacidade: morador não vê liberações de outro apartamento; a portaria não vê liberação vencida/cancelada; os
  **CPFs são apagados 30 dias** depois do vencimento.
- CPF conferido (11 números); nome passa pelo filtro de palavrões.

## Abordagens
1. **Escolhida:** tabelas `liberacoes` (por apartamento, com vencimento) e `liberacao_convidados`, gravação só por
   funções no banco, leitura por RLS (unidade, ou gestão/porteiro enquanto válida).
2. Convidados soltos sem lista: contraria o pedido ("liberação do ap X").
3. Liberação guardada como aviso/notificação: misturaria dados pessoais (CPF) em tabelas lidas por todos.
