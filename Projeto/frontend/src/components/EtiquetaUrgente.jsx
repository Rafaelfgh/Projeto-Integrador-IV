import React, { useState } from 'react';
import { AlertTriangle, Loader2 } from 'lucide-react';
import { supabase } from '../backend/supabaseClient';

// Pílula vermelha "Urgente" (selo de status, como os da lista)
export function EtiquetaUrgente() {
  return <span className="etiqueta-urgente"><AlertTriangle size={12} /> Urgente</span>;
}

// Marcar/desmarcar urgente (síndico, master e funcionários; o banco confere quem pode)
export function BotaoUrgente({ ocorrencia, onMudou }) {
  const [salvando, setSalvando] = useState(false);
  const [erro, setErro] = useState(null);
  if (!ocorrencia || ocorrencia.status === 'Resolvida') return null;
  const urgente = !!ocorrencia.urgente;

  const alternar = async () => {
    setSalvando(true);
    setErro(null);
    const { error } = await supabase.rpc('marcar_urgente', { p_ocorrencia_id: ocorrencia.id, p_urgente: !urgente });
    setSalvando(false);
    if (error) return setErro(error.message);
    onMudou?.();
  };

  return (
    <div className="botao-urgente-area">
      <button type="button" className={`botao-urgente${urgente ? ' ativo' : ''}`} onClick={alternar} disabled={salvando} aria-pressed={urgente}>
        {salvando ? <Loader2 size={15} className="janela-girando" /> : <AlertTriangle size={15} />}
        {urgente ? 'Tirar urgência' : 'Marcar como urgente'}
      </button>
      {urgente && ocorrencia.urgente_por_nome && <small>Marcada por {ocorrencia.urgente_por_nome}</small>}
      {erro && <small className="botao-urgente-erro" role="alert">{erro}</small>}
    </div>
  );
}
