// Testes das regras do Habitare que não dependem de tela nem de banco.
import { normalizarUsuario, usuarioValido, escolherCondominio, rotaDaContagem, condominioDaNotificacao, documentoGestorValido, documentoParaExibir } from './gestor';
// Rodar: npm test (também roda sozinho no GitHub a cada push — ver .github/workflows/ci.yml)
import { describe, it, expect } from 'vitest';
import { apartamentoDe, apartamentoEscolhido, partesDoApartamento, rotuloBloco, descreverUnidade, resumoBloco, VAZIO_UNIDADE } from './unidades';
import { protocoloOcorrencia, protocoloReclamacao, protocoloEncomenda } from './protocolo';
import { combinaBusca, normalizar } from './busca';
import { lerReclamacao, unidadeTexto } from './reclamacao';
import { mascaraCPF, mascaraTelefone, mascaraEmail, mascaraBloco, emailValido, cpfCompleto, somenteLetras } from './mascaras';
import { separarLocal, placaDaOcorrencia } from './placa';
import { resumoDias, horaCurta } from './dependencias';
import { passaFiltroData, anosDe, FILTRO_DATA_VAZIO } from '../components/FiltroData';
import { urgentesPrimeiro } from './statusOcorrencia';
import { CATEGORIA_GERAL, categoriasParaEscolher, especialidadesEscolhiveis, categoriasQueAtende } from './categorias';
import { ordenarAvisos } from './avisos';
import { telaInicial } from './inicio';
import { validarEnquete, percentuais, saidaDoMural } from './enquetes';
import { textoHorario, diaPermitido, DIAS_MUDANCA } from './mudancas';
import { cpfValido, validarConvidados, textoVencimento } from './convidados';

describe('unidades (Bloco → Andar → Apartamento)', () => {
  it('monta o número do apartamento: andar + 2 dígitos', () => {
    expect(apartamentoDe(12, 4)).toBe('1204');
    expect(apartamentoDe(8, 3)).toBe('803');
  });
  it('só devolve o apartamento com bloco, andar e apto escolhidos', () => {
    expect(apartamentoEscolhido({ bloco: 'B', andar: 12, apto: 4 })).toBe('1204');
    expect(apartamentoEscolhido({ ...VAZIO_UNIDADE, bloco: 'B', andar: 12 })).toBe('');
  });
  it('separa andar e posição do número', () => {
    expect(partesDoApartamento('1204')).toEqual({ andar: 12, apto: 4 });
    expect(partesDoApartamento('99')).toBeNull();
    expect(partesDoApartamento('abc')).toBeNull();
  });
  it('escreve o nome do bloco para frases', () => {
    expect(rotuloBloco('A')).toBe('Bloco A');
    expect(rotuloBloco('Torre Norte')).toBe('Torre Norte');
    expect(descreverUnidade('B', '1204')).toBe('Bloco B · Apartamento 1204');
  });
  it('resume o tamanho do bloco no singular e no plural', () => {
    expect(resumoBloco({ andares: 15, aptos_por_andar: 4 })).toBe('15 andares · 4 por andar · 60 apartamentos');
    expect(resumoBloco({ andares: 1, aptos_por_andar: 1 })).toBe('1 andar · 1 por andar · 1 apartamento');
  });
});

describe('protocolos', () => {
  it('usa prefixo, ano e número com 4 dígitos', () => {
    expect(protocoloOcorrencia(10, '2026-06-15T12:00:00')).toBe('OCO-2026-0010');
    expect(protocoloReclamacao(7, '2025-06-15T12:00:00')).toBe('REC-2025-0007');
    expect(protocoloEncomenda(3, '2026-06-15T12:00:00')).toBe('ENC-2026-0003');
  });
});

describe('busca', () => {
  it('ignora acentos e maiúsculas', () => {
    expect(normalizar('Água ÇÃO')).toBe('agua cao');
  });
  it('procura cada palavra, em qualquer ordem e em qualquer campo', () => {
    expect(combinaBusca('agua banheiro', ['Vazamento de Água', 'no banheiro'])).toBe(true);
    expect(combinaBusca('agua cozinha', ['Vazamento de Água', 'no banheiro'])).toBe(false);
  });
  it('busca vazia mostra tudo e campos vazios não quebram', () => {
    expect(combinaBusca('   ', ['qualquer'])).toBe(true);
    expect(combinaBusca('1204', [null, undefined, 'Apto 1204'])).toBe(true);
  });
});

describe('reclamações', () => {
  it('lê tipo, data, hora e texto gravados', () => {
    const r = lerReclamacao('Tipo de Violação: barulho\nData: 2026-11-18\nHora: 23:10\n\nDescrição do Morador: Som alto');
    expect(r).toEqual({ tipo: 'Barulho fora do horário', quando: '18/11/2026 · 23:10', texto: 'Som alto' });
  });
  it('aguenta texto sem o formato (registros antigos)', () => {
    expect(lerReclamacao('Só um texto')).toEqual({ tipo: 'Reclamação', quando: '', texto: 'Só um texto' });
  });
  it('escreve a unidade e limpa prefixos antigos', () => {
    expect(unidadeTexto('b', '801')).toBe('Bloco B · Apto 801');
    expect(unidadeTexto('Ver unidade', 'AP 802')).toBe('Apto 802');
  });
});

describe('máscaras dos cadastros', () => {
  it('CPF e telefone no formato brasileiro', () => {
    expect(mascaraCPF('12345678901')).toBe('123.456.789-01');
    expect(mascaraCPF('123.456')).toBe('123.456');
    expect(mascaraTelefone('61999998888')).toBe('(61) 99999-8888');
    expect(cpfCompleto('123.456.789-01')).toBe(true);
  });
  it('e-mail em minúsculas com um único @', () => {
    expect(mascaraEmail('Davi@@Teste.com')).toBe('davi@teste.com');
    expect(emailValido('davi@teste.com')).toBe(true);
    expect(emailValido('davi@teste')).toBe(false);
  });
  it('bloco é uma letra maiúscula e nome só aceita letras', () => {
    expect(mascaraBloco('b2')).toBe('B');
    expect(somenteLetras('José  da Silva!1')).toBe('José da Silva');
  });
});

describe('placa da ocorrência', () => {
  it('separa o local que a tela anexa no fim da descrição', () => {
    expect(separarLocal('Vazamento\n\nLocal Relacionado: Garagem')).toEqual({ texto: 'Vazamento', local: 'Garagem' });
  });
  it('ocorrência pessoal mostra a unidade; sem local vira "Área comum"', () => {
    expect(placaDaOcorrencia({ privacidade: 'pessoal' }, { bloco: 'B', apartamento: '1204' }).valor).toBe('Bloco B · Apto 1204');
    expect(placaDaOcorrencia({ descricao: 'Sem local' }).valor).toBe('Área comum');
  });
});

describe('filtro por data', () => {
  const dia = new Date(2026, 10, 18, 10, 0); // 18/11/2026 no horário local
  it('sem filtro passa tudo; dia, mês e ano são independentes', () => {
    expect(passaFiltroData(dia, FILTRO_DATA_VAZIO)).toBe(true);
    expect(passaFiltroData(dia, { dia: '18', mes: '', ano: '' })).toBe(true);
    expect(passaFiltroData(dia, { dia: '', mes: '11', ano: '2026' })).toBe(true);
    expect(passaFiltroData(dia, { dia: '19', mes: '', ano: '' })).toBe(false);
    expect(passaFiltroData(null, { dia: '18', mes: '', ano: '' })).toBe(false);
  });
  it('lista os anos dos dados, do mais novo para o mais antigo, sem repetir', () => {
    expect(anosDe([new Date(2025, 5, 1), new Date(2026, 1, 1), null, new Date(2026, 3, 1)])).toEqual([2026, 2025]);
  });
});

describe('dependências e reservas', () => {
  it('resume os dias de funcionamento', () => {
    expect(resumoDias([0, 1, 2, 3, 4, 5, 6])).toBe('todos os dias');
    expect(resumoDias([1, 2, 3, 4, 5])).toBe('Seg a Sex');
    expect(resumoDias([1, 3, 5])).toBe('Seg, Qua, Sex');
  });
  it('mostra a hora sem os segundos', () => {
    expect(horaCurta('08:00:00')).toBe('08:00');
  });
});

describe('ocorrência urgente', () => {
  it('coloca as urgentes primeiro sem bagunçar a ordem dentro de cada grupo', () => {
    const lista = [{ id: 1 }, { id: 2, urgente: true }, { id: 3 }, { id: 4, urgente: true }];
    expect(urgentesPrimeiro(lista).map(o => o.id)).toEqual([2, 4, 1, 3]);
  });
  it('lista vazia continua vazia', () => {
    expect(urgentesPrimeiro([])).toEqual([]);
  });
});

describe('@ do gestor de condomínios', () => {
  it('normaliza: minúsculas, sem @, espaços e acentos', () => {
    expect(normalizarUsuario(' @Carlos.Síndico ')).toBe('carlos.sindico');
  });
  it('tira caracteres fora de [a-z0-9._] e corta em 30', () => {
    expect(normalizarUsuario('a-b c!d')).toBe('abcd');
    expect(normalizarUsuario('x'.repeat(40))).toHaveLength(30);
  });
  it('valida o @ como o banco', () => {
    expect(usuarioValido('ab')).toBe(false);
    expect(usuarioValido('carlos_s.2')).toBe(true);
    expect(usuarioValido('carlos-s')).toBe(false);
  });
});

describe('condomínio aberto pelo gestor', () => {
  const lista = [{ id: 4 }, { id: 12 }];
  it('mantém o escolhido no aparelho se ele ainda estiver na lista', () => {
    expect(escolherCondominio(lista, 12)).toBe(12);
  });
  it('volta para o primeiro se o salvo não estiver mais na lista', () => {
    expect(escolherCondominio(lista, 99)).toBe(4);
    expect(escolherCondominio(lista, null)).toBe(4);
  });
  it('sem condomínios, nenhum', () => {
    expect(escolherCondominio([], 4)).toBeNull();
  });
});

describe('Central do gestor: para onde cada número leva', () => {
  it('cada contagem abre a sua tela', () => {
    expect(rotaDaContagem('analise')).toBe('/ocorrencias-analise');
    expect(rotaDaContagem('pessoais')).toBe('/ocorrencias-pessoais');
    expect(rotaDaContagem('abertas_paradas')).toBe('/abertas-prolongadas');
    expect(rotaDaContagem('andamento_parados')).toBe('/andamento-prolongado');
    expect(rotaDaContagem('urgentes')).toBe('/painel');
  });
  it('chave desconhecida vai para o painel', () => {
    expect(rotaDaContagem('outra')).toBe('/painel');
  });
});

describe('gestor abre notificação de outro condomínio', () => {
  const gestor = { profissional: true, condominio_id: 4, condominios: [{ id: 4 }, { id: 12 }] };
  it('troca para o condomínio da notificação quando é outro dele', () => {
    expect(condominioDaNotificacao(gestor, { condominio_id: 12 })).toBe(12);
  });
  it('não troca se já está aberto, se não é dele ou se não é gestor', () => {
    expect(condominioDaNotificacao(gestor, { condominio_id: 4 })).toBeNull();
    expect(condominioDaNotificacao(gestor, { condominio_id: 99 })).toBeNull();
    expect(condominioDaNotificacao({ ...gestor, profissional: false }, { condominio_id: 12 })).toBeNull();
    expect(condominioDaNotificacao(gestor, { condominio_id: null })).toBeNull();
  });
});

describe('CPF ou CNPJ do gestor', () => {
  it('CPF precisa de 11 números e CNPJ de 14 (com ou sem pontuação)', () => {
    expect(documentoGestorValido('CPF', '123.456.789-09')).toBe(true);
    expect(documentoGestorValido('CPF', '123.456.789')).toBe(false);
    expect(documentoGestorValido('CNPJ', '11.222.333/0001-81')).toBe(true);
    expect(documentoGestorValido('CNPJ', '123.456.789-09')).toBe(false);
    expect(documentoGestorValido('', '12345678909')).toBe(false);
  });
  it('mostra com a máscara; o CPF pode sair escondido no meio', () => {
    expect(documentoParaExibir('CNPJ', '11222333000181')).toBe('CNPJ 11.222.333/0001-81');
    expect(documentoParaExibir('CPF', '12345678909')).toBe('CPF 123.456.789-09');
    expect(documentoParaExibir('CPF', '12345678909', { ocultar: true })).toBe('CPF ***.456.789-**');
    expect(documentoParaExibir('CPF', null)).toBe('');
  });
});

describe('categoria Geral', () => {
  const lista = [
    { slug: 'hidraulica', ativo: true }, { slug: 'areas_comuns', ativo: true },
    { slug: 'geral', ativo: false }, { slug: 'garagem', ativo: true },
  ];
  it('na hora de escolher, Geral entra e Áreas Comuns sai', () => {
    expect(categoriasParaEscolher(lista).map(c => c.slug)).toEqual(['hidraulica', 'geral', 'garagem']);
  });
  it('Geral não é especialidade: todo funcionário já atende', () => {
    expect(especialidadesEscolhiveis(categoriasParaEscolher(lista)).map(c => c.slug)).toEqual(['hidraulica', 'garagem']);
  });
  it('o funcionário atende a Geral, mesmo sem especialidade', () => {
    expect(categoriasQueAtende([])).toEqual([CATEGORIA_GERAL]);
    expect(categoriasQueAtende(['hidraulica', 'geral'])).toEqual(['hidraulica', 'geral']);
  });
});

describe('avisos fixados', () => {
  it('fixados no topo (o fixado mais recente primeiro); o resto na ordem que veio', () => {
    const lista = [
      { id: 1, fixado_em: null },
      { id: 2, fixado_em: '2026-12-01T10:00:00Z' },
      { id: 3, fixado_em: null },
      { id: 4, fixado_em: '2026-12-02T10:00:00Z' },
    ];
    expect(ordenarAvisos(lista).map(a => a.id)).toEqual([4, 2, 1, 3]);
  });
  it('não altera a lista original', () => {
    const lista = [{ id: 1, fixado_em: null }, { id: 2, fixado_em: '2026-12-01T10:00:00Z' }];
    ordenarAvisos(lista);
    expect(lista.map(a => a.id)).toEqual([1, 2]);
  });
});

describe('primeira tela depois do login', () => {
  it('síndico e gestor de condomínios começam na Visão Geral', () => {
    expect(telaInicial({ role: 'SINDICO' })).toBe('/dashboard');
    expect(telaInicial({ role: 'SINDICO', profissional: true })).toBe('/dashboard');
  });
  it('os outros perfis continuam como antes', () => {
    expect(telaInicial({ role: 'MASTER' })).toBe('/painel-master');
    expect(telaInicial({ role: 'FUNCIONARIO' })).toBe('/painel-funcionario');
    expect(telaInicial({ role: 'DEV' })).toBe('/painel-dev');
    expect(telaInicial({ role: 'MORADOR' })).toBe('/avisos');
    expect(telaInicial(null)).toBe('/avisos');
  });
});

describe('enquetes', () => {
  const agora = new Date('2026-12-03T12:00:00Z');
  const amanha = '2026-12-04T12:00:00Z';
  it('aceita pergunta com 2 a 6 opções diferentes e prazo futuro', () => {
    expect(validarEnquete({ titulo: 'Melhor dia?', opcoes: ['Sábado', 'Domingo'], votacaoAte: amanha }, agora)).toBeNull();
  });
  it('recusa pergunta vazia, poucas/muitas opções, repetidas e prazo passado', () => {
    expect(validarEnquete({ titulo: ' ', opcoes: ['A', 'B'], votacaoAte: amanha }, agora)).toMatch(/pergunta/i);
    expect(validarEnquete({ titulo: 'P', opcoes: ['A', ' '], votacaoAte: amanha }, agora)).toMatch(/2 a 6/);
    expect(validarEnquete({ titulo: 'P', opcoes: ['1', '2', '3', '4', '5', '6', '7'], votacaoAte: amanha }, agora)).toMatch(/2 a 6/);
    expect(validarEnquete({ titulo: 'P', opcoes: ['Sim', ' sim '], votacaoAte: amanha }, agora)).toMatch(/repetid/i);
    expect(validarEnquete({ titulo: 'P', opcoes: ['A', 'B'], votacaoAte: '2026-12-02T12:00:00Z' }, agora)).toMatch(/futura/i);
  });
  it('porcentagens inteiras que somam 100', () => {
    expect(percentuais([1, 1, 1])).toEqual([34, 33, 33]);
    expect(percentuais([2, 0])).toEqual([100, 0]);
    expect(percentuais([0, 0])).toEqual([0, 0]);
  });
  it('fica no mural 7 dias depois da votação', () => {
    expect(saidaDoMural(amanha).toISOString()).toBe('2026-12-11T12:00:00.000Z');
  });
});

describe('mudanças', () => {
  const config = { dias_semana: [1, 2, 3, 4, 5, 6], inicio: '08:00:00', fim: '17:30:00' };
  it('horário em texto curto', () => {
    expect(textoHorario('08:00:00', '17:00:00')).toBe('das 8h às 17h');
    expect(textoHorario('08:30:00', '17:30:00')).toBe('das 8h30 às 17h30');
  });
  it('dia permitido: dia da semana configurado, de amanhã até 60 dias', () => {
    const hoje = '2026-12-04'; // sexta
    expect(diaPermitido('2026-12-05', config, hoje)).toBe(true);   // sábado
    expect(diaPermitido('2026-12-06', config, hoje)).toBe(false);  // domingo
    expect(diaPermitido('2026-12-04', config, hoje)).toBe(false);  // hoje
    expect(diaPermitido('2026-12-03', config, hoje)).toBe(false);  // passado
    expect(diaPermitido('2027-02-02', config, hoje)).toBe(true);   // 60 dias
    expect(diaPermitido('2027-02-03', config, hoje)).toBe(false);  // 61 dias
    expect(diaPermitido('2026-12-05', null, hoje)).toBe(false);    // sem configuração
  });
  it('os 7 dias da semana para a configuração', () => {
    expect(DIAS_MUDANCA.map(d => d.valor)).toEqual([0, 1, 2, 3, 4, 5, 6]);
  });
});

describe('convidados', () => {
  it('CPF com 11 números (com ou sem pontuação) e dígitos verificadores certos', () => {
    expect(cpfValido('123.456.789-09')).toBe(true);
    expect(cpfValido('529.982.247-25')).toBe(true);
    expect(cpfValido('1234567890')).toBe(false);
    expect(cpfValido('123.456.789-00')).toBe(false); // dígito errado
    expect(cpfValido('111.111.111-11')).toBe(false); // todos iguais
  });
  it('lista: pelo menos um, nome e CPF de cada, até 50', () => {
    expect(validarConvidados([{ nome: 'Ana Souza', cpf: '123.456.789-09' }])).toBeNull();
    expect(validarConvidados([])).toMatch(/pelo menos um/);
    expect(validarConvidados([{ nome: ' ', cpf: '12345678909' }])).toMatch(/nome/);
    expect(validarConvidados([{ nome: 'Ana', cpf: '123' }])).toMatch(/CPF de Ana/);
    expect(validarConvidados([{ nome: 'Ana', cpf: '123.456.789-00' }])).toMatch(/CPF de Ana/);
    expect(validarConvidados(Array.from({ length: 51 }, (_, i) => ({ nome: `C ${i}`, cpf: '12345678909' })))).toMatch(/50/);
    expect(validarConvidados([{ nome: 'Ana', cpf: '12345678909' }], 50)).toMatch(/50/); // já tem 50 na liberação
  });
  it('vencimento em texto', () => {
    const agora = new Date('2026-12-07T15:00:00');
    expect(textoVencimento('2026-12-07T18:30:00', agora)).toBe('vale até hoje às 18:30');
    expect(textoVencimento('2026-12-08T14:30:00', agora)).toBe('vale até amanhã às 14:30');
    expect(textoVencimento('2026-12-07T14:00:00', agora)).toBe('vencida');
  });
});

// Anexos das ocorrências/reclamações: o banco guarda o link público antigo ou só o caminho
import { caminhoAnexo } from './anexos';

describe('caminhoAnexo', () => {
  const base = 'https://jriqexuopvbsomzvhbgj.supabase.co/storage/v1/object/public/anexos/';
  it('tira o caminho de dentro do link público antigo', () => {
    expect(caminhoAnexo(base + 'abc-123.jpg')).toBe('abc-123.jpg');
    expect(caminhoAnexo(base + 'reclamacao-abc-xyz.JPG')).toBe('reclamacao-abc-xyz.JPG');
  });
  it('aceita o caminho já sozinho (fotos novas)', () => {
    expect(caminhoAnexo('abc-123.webp')).toBe('abc-123.webp');
  });
  it('ignora link de outro lugar e valor vazio', () => {
    expect(caminhoAnexo('https://exemplo.com/foto.jpg')).toBeNull();
    expect(caminhoAnexo('')).toBeNull();
    expect(caminhoAnexo(null)).toBeNull();
  });
  it('decodifica caracteres do link', () => {
    expect(caminhoAnexo(base + 'foto%20nova.jpg')).toBe('foto nova.jpg');
  });
});
