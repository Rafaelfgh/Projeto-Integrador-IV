import { supabase } from '../backend/supabaseClient';
import { escolherCondominio, CHAVE_CONDOMINIO_GESTOR } from '../utils/gestor';

// Converte o retorno da RPC meu_perfil() no formato usado pelas telas
const perfilParaUsuario = (perfil) => ({
  id: perfil.id,
  name: perfil.nome || 'Usuário',
  email: perfil.email || '',
  role: perfil.papel,
  status: perfil.status || 'ATIVO',
  condominio_id: perfil.condominio_id,
  condominio_nome: perfil.condominio_nome || '',
  unidade: perfil.bloco && perfil.apartamento
    ? `Bloco ${perfil.bloco}, Apt ${perfil.apartamento}`
    : (perfil.condominio_nome || 'Sem unidade'),
  bloco: perfil.bloco || '',
  apartamento: perfil.apartamento || '',
  phone: perfil.telefone || '',
  cpf: perfil.cpf || '',
  especialidades: perfil.especialidades || [],
  precisaTrocarSenha: !!perfil.precisa_trocar_senha,
  porteiro: !!perfil.porteiro, // funcionário da portaria: registra encomendas
  foto: perfil.foto || null, // funcionário: caminho da foto na pasta privada "funcionarios"
  motivoRecusa: perfil.motivo_recusa || '',
  // Gestor de condomínios (síndico profissional): vários condomínios, sem funções de morador
  profissional: !!perfil.profissional,
  usuario: perfil.usuario || '',
  condominios: perfil.condominios || [],
});

// Busca papel, condomínio e status do usuário logado direto no banco
export const carregarPerfil = async () => {
  const { data, error } = await supabase.rpc('meu_perfil');
  if (error) throw error;
  if (!data) return null;
  const usuario = perfilParaUsuario(data);
  if (usuario.profissional) {
    // Gestor: abre o condomínio que deixou escolhido neste aparelho (se ainda administra)
    let salvo = null;
    try { salvo = localStorage.getItem(CHAVE_CONDOMINIO_GESTOR); } catch { /* sem armazenamento */ }
    const id = escolherCondominio(usuario.condominios, salvo);
    usuario.condominio_id = id;
    usuario.condominio_nome = usuario.condominios.find(c => c.id === id)?.nome || '';
    usuario.unidade = usuario.condominio_nome || 'Gestor de condomínios';
  }
  return usuario;
};
