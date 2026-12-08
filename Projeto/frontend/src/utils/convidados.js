// Regras dos convidados liberados que não dependem de tela nem de banco (o banco confere de novo).

export const MAX_CONVIDADOS = 50;

// 11 números, sem todos iguais, com os dois dígitos verificadores certos (mesma regra do banco)
export const cpfValido = (cpf) => {
  const d = String(cpf ?? '').replace(/\D/g, '');
  if (d.length !== 11 || /^(\d)\1{10}$/.test(d)) return false;
  const digito = (n) => {
    const soma = [...d.slice(0, n)].reduce((t, c, i) => t + Number(c) * (n + 1 - i), 0);
    const resto = (soma * 10) % 11;
    return resto === 10 ? 0 : resto;
  };
  return digito(9) === Number(d[9]) && digito(10) === Number(d[10]);
};

// Mensagem do primeiro problema da lista, ou null. jaNaLiberacao = convidados que a liberação já tem.
export const validarConvidados = (lista, jaNaLiberacao = 0) => {
  const preenchidos = (lista || []).filter(c => String(c.nome ?? '').trim() || String(c.cpf ?? '').trim());
  if (preenchidos.length === 0) return 'Adicione pelo menos um convidado.';
  if (preenchidos.length + jaNaLiberacao > MAX_CONVIDADOS) return `Uma liberação aceita até ${MAX_CONVIDADOS} convidados.`;
  for (const c of preenchidos) {
    const nome = String(c.nome ?? '').trim();
    if (nome.length < 2) return 'Informe o nome de cada convidado.';
    if (!cpfValido(c.cpf)) return `O CPF de ${nome} não é válido. Confira os números.`;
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
