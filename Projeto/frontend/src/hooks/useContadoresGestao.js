import { useEffect, useState } from 'react';
import { supabase } from '../backend/supabaseClient';
import { useAuth } from '../contexts/AuthContext';

// Nome do evento disparado quando uma ocorrência muda de status, para as
// bolinhas do menu se atualizarem na hora (sem esperar o próximo ciclo).
export const EVENTO_CONTADORES = 'habitare:contadores';
export const avisarMudancaOcorrencias = () => window.dispatchEvent(new Event(EVENTO_CONTADORES));

// Quantidades das bolinhas do menu do síndico/master:
// analise = ocorrências do mural em análise; pessoais = pessoais em análise;
// moradores_pendentes = moradores aguardando aprovação (bolinha do master).
// Guardados entre as trocas de tela: o menu mostra o último valor na hora e só
// busca de novo se já passou um tempinho (ou se alguém avisou que mudou).
// O cache é de UM usuário em UM condomínio: trocou de conta ou de condomínio (gestor), descarta.
const ZERADO = { analise: 0, pessoais: 0, abertas_paradas: 0, andamento_parados: 0, urgentes: 0, reclamacoes_abertas: 0, moradores_pendentes: 0, mudancas_sem_aviso: 0 };
let cache = { usuario: null, valor: ZERADO, em: 0 };
const VALIDADE = 30000;

export const useContadoresGestao = (ativo) => {
  const { currentUser } = useAuth();
  const condominio = currentUser?.condominio_id ?? null;
  const usuario = currentUser?.id ? `${currentUser.id}:${condominio}` : null;
  const [contadores, setContadores] = useState(cache.usuario === usuario ? cache.valor : ZERADO);

  useEffect(() => {
    if (!ativo || !usuario || !condominio) return undefined;
    if (cache.usuario !== usuario) {
      cache = { usuario, valor: ZERADO, em: 0 };
      setContadores(ZERADO);
    }
    let vivo = true;
    const carregar = async () => {
      const { data, error } = await supabase.rpc('contadores_do_condominio', { p_condominio: condominio });
      if (error) console.error('Erro ao carregar contadores:', error);
      if (data && cache.usuario === usuario) cache = { usuario, valor: data, em: Date.now() };
      if (vivo && data) setContadores(data);
    };
    if (Date.now() - cache.em > VALIDADE) carregar();
    const intervalo = setInterval(carregar, 60000);
    window.addEventListener(EVENTO_CONTADORES, carregar);
    return () => {
      vivo = false;
      clearInterval(intervalo);
      window.removeEventListener(EVENTO_CONTADORES, carregar);
    };
  }, [ativo, usuario, condominio]);

  return contadores;
};
