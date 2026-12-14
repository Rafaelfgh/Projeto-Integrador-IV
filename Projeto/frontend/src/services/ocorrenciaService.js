import { supabase } from '../backend/supabaseClient';
import { reduzirImagem } from '../utils/imagem';
import { caminhoAnexo } from '../utils/anexos';

// Colunas usadas nas telas de ocorrência (inclui andamento e conclusão)
export const OCORRENCIA_CAMPOS =
  'id, titulo, descricao, categoria, status, privacidade, created_at, updated_at, anexos, ' +
  'atribuido_a, morador_id, pronunciamento, pronunciamento_em, analise_em, analise_por, analise_motivo, ' +
  'andamento_descricao, andamento_em, andamento_por, andamento_por_nome, ' +
  'conclusao_descricao, conclusao_evidencias, concluida_em, concluida_por, concluida_por_nome, ' +
  'urgente, urgente_em, urgente_por_nome';

// Mínimo de caracteres exigido pelo banco para descrever andamento/conclusão
export const MIN_DESCRICAO = 5;

// Nomes de quem aparece nas ocorrências (moradores/síndico e funcionários)
export const carregarNomes = async (ids) => {
  const unicos = [...new Set(ids.filter(Boolean))];
  if (unicos.length === 0) return {};
  const [moradores, funcionarios] = await Promise.all([
    supabase.rpc('nomes_moradores', { p_ids: unicos }),
    supabase.from('Funcionarios').select('id, nome').in('id', unicos),
  ]);
  const nomes = {};
  (moradores.data || []).forEach(m => { nomes[m.id] = m.nome; });
  (funcionarios.data || []).forEach(f => { nomes[f.id] = f.nome; });
  return nomes;
};

// Fotos de prova ficam em bucket privado: gera links temporários (1 h).
// O banco só assina fotos de ocorrências que a pessoa pode ver.
export const assinarEvidencias = async (caminhos) => {
  const unicos = [...new Set(caminhos.filter(Boolean))];
  if (unicos.length === 0) return {};
  const { data, error } = await supabase.storage.from('evidencias').createSignedUrls(unicos, 3600);
  if (error) {
    console.error('Erro ao gerar links das provas:', error);
    return {};
  }
  return Object.fromEntries((data || []).filter(d => d.signedUrl).map(d => [d.path, d.signedUrl]));
};

// Fotos que o morador anexou (bucket privado 'anexos'): links temporários de 1 h.
// Devolve { valorGuardadoNoBanco: linkTemporario }; o banco só assina o que a pessoa pode ver.
export const assinarAnexos = async (valores) => {
  const lista = (valores || []).filter(Boolean);
  const caminhos = [...new Set(lista.map(caminhoAnexo).filter(Boolean))];
  if (caminhos.length === 0) return {};
  const { data, error } = await supabase.storage.from('anexos').createSignedUrls(caminhos, 3600);
  if (error) {
    console.error('Erro ao gerar links dos anexos:', error);
    return {};
  }
  const porCaminho = Object.fromEntries((data || []).filter(d => d.signedUrl).map(d => [d.path, d.signedUrl]));
  return Object.fromEntries(lista.map(v => [v, porCaminho[caminhoAnexo(v)]]).filter(([, link]) => link));
};

// Troca os anexos guardados pelos links temporários (some o que não pôde ser assinado)
export const anexosAssinados = (anexos, mapa) =>
  (Array.isArray(anexos) ? anexos : []).map(a => mapa[a]).filter(Boolean);

// Envia fotos (reduzidas) para <condominio>/<ocorrencia>/[subpasta/]<arquivo> e devolve os caminhos
// (subpasta 'conversa' = fotos da conversa das ocorrências pessoais)
export const enviarEvidencias = async (condominioId, ocorrenciaId, originais, subpasta = '') => {
  const caminhos = [];
  for (const original of originais) {
    const arquivo = await reduzirImagem(original);
    const ext = arquivo.name.split('.').pop()?.toLowerCase() || 'jpg';
    const pasta = subpasta ? `${condominioId}/${ocorrenciaId}/${subpasta}` : `${condominioId}/${ocorrenciaId}`;
    const caminho = `${pasta}/${crypto.randomUUID()}.${ext}`;
    const { error } = await supabase.storage.from('evidencias').upload(caminho, arquivo);
    if (error) throw new Error(`Falha ao enviar a foto ${arquivo.name}: ${error.message}`);
    caminhos.push(caminho);
  }
  return caminhos;
};

export const mudarStatus = async (ocorrenciaId, status, descricao = null, evidencias = []) => {
  const { error } = await supabase.rpc('mudar_status_ocorrencia', {
    p_ocorrencia_id: ocorrenciaId,
    p_status: status,
    p_descricao: descricao,
    p_evidencias: evidencias,
  });
  if (error) throw new Error(error.message);
};
