// Regras do Mural de Avisos e Eventos que não dependem de tela nem de banco.

// Fixados no topo (o fixado mais recente primeiro); os demais na ordem em que vieram (mais novos primeiro)
export const ordenarAvisos = (lista) => {
  const fixados = (lista || []).filter(a => a.fixado_em)
    .sort((a, b) => new Date(b.fixado_em) - new Date(a.fixado_em));
  return [...fixados, ...(lista || []).filter(a => !a.fixado_em)];
};
