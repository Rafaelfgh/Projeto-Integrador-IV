// Regras do Gestor de condomínios (síndico profissional) que não dependem de tela nem de banco.

// @ único: minúsculas, sem @, espaços e acentos; só letras, números, ponto e sublinhado; até 30
export const normalizarUsuario = (texto) =>
  String(texto ?? '')
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9._]/g, '')
    .slice(0, 30);

// Mesma regra do banco (check da coluna sindicos_profissionais.usuario)
export const usuarioValido = (u) => /^[a-z0-9._]{3,30}$/.test(String(u ?? ''));

// Chave do aparelho com o condomínio que o gestor deixou aberto
export const CHAVE_CONDOMINIO_GESTOR = 'habitare:condominio-gestor';

// O salvo, se ele ainda administra esse condomínio; senão o primeiro; sem nenhum, null
export const escolherCondominio = (lista, salvo) => {
  if (!Array.isArray(lista) || lista.length === 0) return null;
  const alvo = Number(salvo);
  return lista.some(c => c.id === alvo) ? alvo : lista[0].id;
};

// Central do gestor: a tela que cada contagem abre (no condomínio do cartão)
const ROTAS_CONTAGEM = {
  analise: '/ocorrencias-analise',
  pessoais: '/ocorrencias-pessoais',
  abertas_paradas: '/abertas-prolongadas',
  andamento_parados: '/andamento-prolongado',
  urgentes: '/painel',
};
export const rotaDaContagem = (chave) => ROTAS_CONTAGEM[chave] || '/painel';

// Notificação de outro condomínio do gestor: para qual condomínio trocar antes de abrir (null = não troca)
export const condominioDaNotificacao = (usuario, notificacao) => {
  const id = Number(notificacao?.condominio_id);
  if (!usuario?.profissional || !id || id === usuario.condominio_id) return null;
  return (usuario.condominios || []).some(c => c.id === id) ? id : null;
};

// CPF (11 números) ou CNPJ (14 números) do gestor — mesma regra do banco
export const documentoGestorValido = (tipo, documento) => {
  const n = String(documento ?? '').replace(/\D/g, '').length;
  return (tipo === 'CPF' && n === 11) || (tipo === 'CNPJ' && n === 14);
};

// "CPF 123.456.789-09" / "CNPJ 11.222.333/0001-81"; ocultar esconde o começo e o fim do CPF
export const documentoParaExibir = (tipo, documento, { ocultar = false } = {}) => {
  const d = String(documento ?? '').replace(/\D/g, '');
  if (!d) return '';
  if (tipo === 'CNPJ') return `CNPJ ${d.replace(/^(\d{2})(\d{3})(\d{3})(\d{4})(\d{2})$/, '$1.$2.$3/$4-$5')}`;
  const cpf = d.replace(/^(\d{3})(\d{3})(\d{3})(\d{2})$/, '$1.$2.$3-$4');
  return `CPF ${ocultar ? cpf.replace(/^\d{3}/, '***').replace(/\d{2}$/, '**') : cpf}`;
};
