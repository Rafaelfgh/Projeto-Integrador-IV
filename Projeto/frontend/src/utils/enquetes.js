// Regras das enquetes do mural que não dependem de tela nem de banco (o banco confere de novo).

export const MIN_OPCOES = 2;
export const MAX_OPCOES = 6;
const DIAS_NO_MURAL = 7; // depois da votação, para todos verem o resultado

// Mensagem do primeiro problema, ou null se a enquete pode ser publicada
export const validarEnquete = ({ titulo, opcoes, votacaoAte }, agora = new Date()) => {
  if (!String(titulo ?? '').trim()) return 'Escreva a pergunta da enquete.';
  const preenchidas = (opcoes || []).map(o => String(o ?? '').trim()).filter(Boolean);
  if (preenchidas.length < MIN_OPCOES || preenchidas.length > MAX_OPCOES) return 'A enquete precisa de 2 a 6 opções.';
  if (new Set(preenchidas.map(o => o.toLowerCase())).size !== preenchidas.length) return 'Há opções repetidas.';
  if (!votacaoAte || new Date(votacaoAte) <= agora) return 'A votação precisa terminar numa data futura.';
  return null;
};

// Porcentagens inteiras que somam 100 (maiores restos ganham o ponto que sobra; empate: a primeira)
export const percentuais = (votos) => {
  const total = votos.reduce((t, v) => t + v, 0);
  if (!total) return votos.map(() => 0);
  const exatos = votos.map(v => (v * 100) / total);
  const base = exatos.map(Math.floor);
  let falta = 100 - base.reduce((t, v) => t + v, 0);
  const ordem = exatos.map((e, i) => [e - base[i], i]).sort((a, b) => b[0] - a[0] || a[1] - b[1]);
  for (const [, i] of ordem) { if (falta <= 0) break; base[i] += 1; falta -= 1; }
  return base;
};

// Quando a enquete sai do mural: 7 dias depois do fim da votação
export const saidaDoMural = (votacaoAte) => new Date(new Date(votacaoAte).getTime() + DIAS_NO_MURAL * 864e5);
