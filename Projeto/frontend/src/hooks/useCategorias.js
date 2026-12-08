import { useEffect, useState } from 'react';
import { supabase } from '../backend/supabaseClient';
import { categoriasParaEscolher } from '../utils/categorias';

// Lista fixa de categorias de ocorrência (tabela categorias_ocorrencia).
// É a mesma lista usada nas especialidades dos funcionários.
// Carrega as ativas + a "Geral" (no banco ela fica inativa até a troca no site oficial).
// categorias = para escolher (sem "Áreas Comuns"); porSlug/rotulo conhecem todas (ocorrências antigas).
let cache = null;
let pendente = null;

const carregar = () => {
  if (!pendente) {
    pendente = supabase
      .from('categorias_ocorrencia')
      .select('slug, nome, descricao, icone')
      .or('ativo.eq.true,slug.eq.geral')
      .order('ordem')
      .then(({ data, error }) => {
        if (error) {
          pendente = null;
          throw error;
        }
        cache = data || [];
        return cache;
      });
  }
  return pendente;
};

export const useCategorias = () => {
  const [categorias, setCategorias] = useState(cache || []);

  useEffect(() => {
    if (cache) return;
    let ativo = true;
    carregar()
      .then(lista => { if (ativo) setCategorias(lista); })
      .catch(err => console.error('Erro ao carregar categorias:', err));
    return () => { ativo = false; };
  }, []);

  const porSlug = Object.fromEntries(categorias.map(c => [c.slug, c]));
  const paraEscolher = categoriasParaEscolher(categorias);
  const rotulo = (slug) => {
    const c = porSlug[slug];
    // só o nome: os pictogramas vêm de components/Placa.jsx (sem emoji como ícone)
    return c ? c.nome : (slug || 'Outros');
  };

  return { categorias: paraEscolher, porSlug, rotulo };
};
