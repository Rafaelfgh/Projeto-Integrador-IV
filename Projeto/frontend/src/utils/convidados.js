// Regras dos convidados liberados que não dependem de tela nem de banco (o banco confere de novo).

export const MAX_CONVIDADOS = 50;

export const cpfValido = (cpf) => String(cpf ?? '').replace(/\D/g, '').length === 11;

// Mensagem do primeiro problema da lista, ou null. jaNaLiberacao = convidados que a liberação já tem.
export const validarConvidados = (lista, jaNaLiberacao = 0) => {
  const preenchidos = (lista || []).filter(c => String(c.nome ?? '').trim() || String(c.cpf ?? '').trim());
  if (preenchidos.length === 0) return 'Adicione pelo menos um convidado.';
  if (preenchidos.length + jaNaLiberacao > MAX_CONVIDADOS) return `Uma liberação aceita até ${MAX_CONVIDADOS} convidados.`;
  for (const c of preenchidos) {
    const nome = String(c.nome ?? '').trim();
    if (nome.length < 2) return 'Informe o nome de cada convidado.';
    if (!cpfValido(c.cpf)) return `O CPF de ${nome} precisa ter 11 números.`;
  }
  return null;
};

// "vale até hoje às 18:30" / "vale até amanhã às 14:30" / "vencida"
export const textoVencimento = (expira, agora = new Date()) => {
  const fim = new Date(expira);
  if (fim <= agora) return 'vencida';
  const hora = fim.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
  const mesmoDia = (a, b) => a.toDateString() === b.toDateString();
  const amanha = new Date(agora); amanha.setDate(amanha.getDate() + 1);
  const dia = mesmoDia(fim, agora) ? 'hoje' : mesmoDia(fim, amanha) ? 'amanhã' : fim.toLocaleDateString('pt-BR');
  return `vale até ${dia} às ${hora}`;
};
