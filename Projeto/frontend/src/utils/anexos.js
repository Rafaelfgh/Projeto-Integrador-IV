// Fotos das ocorrências e reclamações ficam no bucket privado 'anexos'.
// Registros antigos guardam o link público inteiro; os novos guardam só o caminho.
// Esta função devolve o caminho dentro do bucket nos dois casos (ou null).
const LINK_ANEXO = /\/storage\/v1\/object\/(?:public|sign|authenticated)\/anexos\/([^?#]+)/;

export const caminhoAnexo = (valor) => {
  if (!valor) return null;
  const texto = String(valor);
  const achado = texto.match(LINK_ANEXO);
  if (achado) {
    try { return decodeURIComponent(achado[1]); } catch { return achado[1]; }
  }
  return /^[a-z]+:/i.test(texto) ? null : texto;
};
