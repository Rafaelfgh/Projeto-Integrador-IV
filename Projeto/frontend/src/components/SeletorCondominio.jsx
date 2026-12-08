import React from 'react';
import { Building2 } from 'lucide-react';
import { useAuth } from '../contexts/AuthContext';

// Gestor de condomínios: escolhe qual condomínio está administrando (no topo, ao lado do sino).
// Trocar recarrega a página na Central, para nenhuma tela ficar com dados do condomínio anterior.
export default function SeletorCondominio() {
  const { currentUser, trocarCondominio } = useAuth();
  const lista = currentUser?.condominios || [];
  if (!currentUser?.profissional || lista.length === 0) return null;

  if (lista.length === 1) {
    return (
      <span className="seletor-condominio seletor-condominio-unico" title="Condomínio que você está administrando">
        <Building2 size={16} aria-hidden="true" /> {lista[0].nome}
      </span>
    );
  }

  return (
    <label className="seletor-condominio" title="Trocar de condomínio">
      <Building2 size={16} aria-hidden="true" />
      <span className="sr-only">Condomínio que você está administrando</span>
      <select value={currentUser.condominio_id ?? ''} onChange={(e) => trocarCondominio(Number(e.target.value))}>
        {lista.map(c => <option key={c.id} value={c.id}>{c.nome}</option>)}
      </select>
    </label>
  );
}
