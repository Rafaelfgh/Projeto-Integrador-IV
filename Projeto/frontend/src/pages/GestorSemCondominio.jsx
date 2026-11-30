import React from 'react';
import { useNavigate } from 'react-router-dom';
import { Building2, LogOut, User } from 'lucide-react';
import { useAuth } from '../contexts/AuthContext';

// Gestor de condomínios que ainda não foi nomeado síndico em nenhum condomínio
export default function GestorSemCondominio() {
  const { currentUser, logout } = useAuth();
  const navigate = useNavigate();

  return (
    <div className="gestor-espera">
      <div className="gestor-espera-card">
        <div className="gestor-espera-icone"><Building2 size={30} /></div>
        <h2>Nenhum condomínio ainda</h2>
        <p>
          Para administrar um condomínio, passe o seu @ ao Master do condomínio. Ele abre
          <strong> Administração → Síndico</strong>, busca o seu @ e nomeia você.
        </p>
        <p className="gestor-espera-arroba">@{currentUser?.usuario}</p>
        <p className="gestor-espera-dica">Depois de nomeado, você recebe um aviso. Entre de novo para ver o condomínio.</p>
        <div className="gestor-espera-acoes">
          <button type="button" onClick={() => navigate('/perfil')}><User size={15} /> Meu perfil</button>
          <button type="button" onClick={() => { logout(); navigate('/login'); }}><LogOut size={15} /> Sair</button>
        </div>
      </div>
    </div>
  );
}
