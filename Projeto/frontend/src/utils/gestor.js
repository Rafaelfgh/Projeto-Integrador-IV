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
