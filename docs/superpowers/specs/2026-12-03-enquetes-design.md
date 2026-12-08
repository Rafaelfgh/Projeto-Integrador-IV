# Enquetes no Mural de Avisos e Eventos — design

Aprovado pelo Davi em 03/12/2026 ("a proposta é essa mesma"; voto: opção A). Só na `teste/melhorias`.
Banco compartilhado com o site oficial: mudanças aditivas.

## O que é
O síndico, o gestor ou o Master publica uma **enquete** no Mural de Avisos e Eventos; o condomínio vota.

## Decidido pelo Davi
- **Um voto por apartamento** (como assembleia): o primeiro morador do apartamento que votar decide; os demais
  moradores do apartamento veem "Seu apartamento já votou: <opção>".
- Uma escolha por voto; **2 a 6 opções**.
- Resultado em porcentagem: aparece para quem (cujo apartamento) já votou e, para todos, quando a votação fecha.
- **Voto secreto**: ninguém vê quem votou em quê; a gestão vê só a contagem (a qualquer momento).
- **Funcionários não votam** (veem o resultado quando fecha).

## Decisões do Claude (para o Davi conferir)
- Enquete é um **terceiro tipo** de item do mural (além de Aviso e Evento): reaproveita a notificação a todos
  ("Nova enquete: …"), as imagens, o fixar no topo e a gestão (encerrar/excluir).
- **Duas datas**: "Votação até" (escolhida pela gestão) e a saída do mural = votação + 7 dias, para todos verem o
  resultado (hoje o aviso vencido some para moradores).
- Gestor de condomínios e Master sem apartamento não votam (não são unidade). Síndico morador vota pelo apartamento dele.
- "Encerrar agora" numa enquete fecha a votação e a tira do mural (mesmo comportamento dos avisos).
- No site oficial (versão antiga) uma enquete criada na versão de teste aparece como um aviso comum, sem opções.

## Abordagens consideradas
1. **Escolhida: tipo 'enquete' na tabela de avisos + tabelas de opções e votos + funções no banco**
   (criar, votar, resultado). Reaproveita mural, notificação, fixar, imagens, permissões.
2. Tela/tabela de enquetes separada: duplicaria mural, notificações e fixar; o Davi pediu enquete dentro de
   "Avisos e Eventos".
3. Votos lidos direto da tabela pela tela: quebraria o voto secreto (a tabela exporia quem votou).

## Regras técnicas
- Votos só por função no banco; a tabela de votos não é legível por ninguém (voto secreto).
- Unicidade no banco: um voto por (enquete, bloco, apartamento).
- Votar exige: morador ATIVO do condomínio com bloco e apartamento; votação aberta; opção da própria enquete.
