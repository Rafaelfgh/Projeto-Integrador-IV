// Regras das categorias de ocorrência que não dependem de tela nem de banco.

// "Geral": qualquer funcionário atende (não é especialidade de ninguém)
export const CATEGORIA_GERAL = 'geral';
// "Áreas Comuns" foi substituída pela Geral (no banco ela fica até a troca no site oficial)
const SUBSTITUIDA = 'areas_comuns';

// Lista para escolher numa nova ocorrência ou num filtro: Geral entra, Áreas Comuns sai
export const categoriasParaEscolher = (lista) => (lista || []).filter(c => c.slug !== SUBSTITUIDA);

// Especialidades que o síndico/Master marca no funcionário: todas menos a Geral
export const especialidadesEscolhiveis = (categorias) => (categorias || []).filter(c => c.slug !== CATEGORIA_GERAL);

// Categorias do mural que o funcionário atende: as especialidades dele + Geral
export const categoriasQueAtende = (especialidades) =>
  [...new Set([...(especialidades || []), CATEGORIA_GERAL])];
