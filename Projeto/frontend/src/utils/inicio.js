// Primeira tela de cada perfil depois do login (e para onde volta quem abre uma tela que não é dele).
// Síndico e gestor de condomínios começam na Visão Geral (dashboard) do condomínio aberto.
const INICIO_POR_PAPEL = {
  DEV: '/painel-dev',
  MASTER: '/painel-master',
  SINDICO: '/dashboard',
  FUNCIONARIO: '/painel-funcionario',
  MORADOR: '/avisos',
};

export const telaInicial = (usuario) => INICIO_POR_PAPEL[usuario?.role] || '/avisos';
