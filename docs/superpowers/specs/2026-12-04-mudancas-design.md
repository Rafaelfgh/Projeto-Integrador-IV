# Agendamento de mudança — design

Aprovado pelo Davi em 04/12/2026. Só na `teste/melhorias`. Banco compartilhado: só acréscimos.

## O que é e por quê
O morador avisa o condomínio que vai fazer mudança escolhendo o dia; o síndico acompanha as próximas mudanças e
anuncia no mural que o elevador de serviço do bloco estará em uso.

## Decidido pelo Davi
- O **síndico/Master define o horário** permitido; o morador escolhe **só o dia** e vê "mudanças das X às Y".
- **Bloqueio por bloco** (opção A): um dia ocupado vale para o bloco daquela mudança (o elevador de serviço é do
  bloco); outro bloco pode ter mudança no mesmo dia.
- Ao agendar, o síndico é notificado. Aba de mudanças para o síndico ver as próximas.
- O aviso no mural é **disparado pelo síndico** (botão com texto pronto), não automático — o morador pode errar o
  dia ou desistir.

## Propostas do Claude (aceitas)
- **Administração → Mudanças**: dias da semana permitidos + horário (das X às Y). Sem configuração, o morador vê
  "Agendamento de mudança ainda não liberado pela administração".
- Morador: aba "Mudança"; calendário de até 60 dias (a partir de amanhã), dias ocupados no bloco dele bloqueados;
  **um agendamento por vez** por apartamento; pode cancelar.
- Painel do Síndico → "Mudanças": próximas mudanças com bloco, apartamento, morador, data e selo
  **"Não avisado"/"Avisado"**; bolinha no menu com as não avisadas.
- Texto do aviso: "Mudança no Bloco B em 12/12, das 8h às 17h: o elevador de serviço estará em uso." — **sem o
  apartamento** (privacidade). O aviso sai do mural no fim do dia da mudança (horário final).
- Se o morador cancelar uma mudança já anunciada, o aviso sai do mural sozinho e o síndico é notificado.

## Abordagens
1. **Escolhida:** tabelas próprias (`mudanca_config`, `mudancas`) + funções no banco (agendar, cancelar, dias
   ocupados, avisar no mural). Regras de bloqueio e privacidade ficam no banco.
2. Mudança como uma "dependência" das Reservas: misturaria regras (a reserva é por espaço, a mudança é por bloco,
   com aviso no mural e horário fixo) e confundiria a tela de Reservas.
3. Só tela, gravando direto na tabela: o morador precisaria ler mudanças de vizinhos para saber os dias ocupados
   (exporia quem vai mudar).

## Regras técnicas
- Dia ocupado: único por (condomínio, bloco, dia) entre as agendadas; bloco/apartamento comparados sem diferença de
  maiúsculas/espaços (mesma regra das enquetes).
- O morador vê só os **dias** ocupados do bloco dele, nunca quem agendou.
- Dia precisa ser um dia da semana permitido, de amanhã até 60 dias.
