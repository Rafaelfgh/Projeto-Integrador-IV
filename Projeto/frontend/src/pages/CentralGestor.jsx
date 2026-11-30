import React, { useState, useEffect, useCallback } from 'react';
import { useNavigate } from 'react-router-dom';
import { Menu, RefreshCw, Building2, ArrowRight, ScanSearch, Home, AlarmClock, Hourglass, AlertTriangle } from 'lucide-react';
import Sidebar from '../components/Sidebar';
import NotificationMenu from '../components/NotificationMenu';
import AvatarUsuario from '../components/AvatarUsuario';
import ErroCarregamento from '../components/ErroCarregamento';
import { useAuth } from '../contexts/AuthContext';
import { supabase } from '../backend/supabaseClient';
import { rotaDaContagem } from '../utils/gestor';
import './Dashboard.css';

// As 5 contagens de cada condomínio (ordem do cartão)
const CONTAGENS = [
  ['urgentes', AlertTriangle, 'Urgentes'],
  ['analise', ScanSearch, 'Em análise'],
  ['pessoais', Home, 'Pessoais'],
  ['abertas_paradas', AlarmClock, 'Abertas +2 dias'],
  ['andamento_parados', Hourglass, 'Em andamento +2 dias'],
];

// Central do Gestor de condomínios: um cartão por condomínio que ele administra
export default function CentralGestor() {
  const { currentUser, trocarCondominio } = useAuth();
  const navigate = useNavigate();
  const [sidebarOpen, setSidebarOpen] = useState(false);
  const [itens, setItens] = useState([]);
  const [carregando, setCarregando] = useState(true);
  const [erro, setErro] = useState(false);

  const carregar = useCallback(async () => {
    setCarregando(true);
    setErro(false);
    const { data, error } = await supabase.rpc('central_do_gestor');
    if (error) {
      console.error('Erro ao carregar a central:', error);
      setErro(true);
    } else {
      setItens(data || []);
    }
    setCarregando(false);
  }, []);

  useEffect(() => { carregar(); }, [carregar]);

  // Abre a tela no condomínio do cartão (trocar de condomínio recarrega a página)
  const abrir = (id, destino) => {
    if (id === currentUser?.condominio_id) navigate(destino);
    else trocarCondominio(id, destino);
  };

  return (
    <div className="dashboard-layout">
      {sidebarOpen && <div className="sidebar-overlay" onClick={() => setSidebarOpen(false)} />}
      <Sidebar sidebarOpen={sidebarOpen} setSidebarOpen={setSidebarOpen} />

      <main className="main-content">
        <header className="main-header" style={{ borderBottom: 'none' }}>
          <div className="header-left">
            <button className="mobile-menu-btn" onClick={() => setSidebarOpen(true)}><Menu size={20} /></button>
            <div className="header-breadcrumbs">
              <h2 className="header-title">Central</h2>
              <p className="header-date">O que precisa da sua atenção em cada condomínio que você administra</p>
            </div>
          </div>
          <div className="header-right">
            <NotificationMenu />
            <div onClick={() => navigate('/perfil')} style={{ display: 'flex', alignItems: 'center', borderLeft: '1px solid #e2e8f0', paddingLeft: '1rem', cursor: 'pointer' }}>
              <AvatarUsuario nome={currentUser?.name} foto={currentUser?.foto} tamanho={36} />
            </div>
          </div>
        </header>

        <div className="dashboard-content-scroll">
          {carregando ? (
            <div className="central-vazio"><RefreshCw size={28} className="oc-spin" /><p>Carregando…</p></div>
          ) : erro ? (
            <ErroCarregamento onTentar={carregar} />
          ) : itens.length === 0 ? (
            <div className="central-vazio"><Building2 size={28} /><p>Você não administra nenhum condomínio no momento.</p></div>
          ) : (
            <div className="central-grade">
              {itens.map(c => {
                const atual = c.id === currentUser?.condominio_id;
                return (
                  <article key={c.id} className={`central-cartao${atual ? ' atual' : ''}`}>
                    <header className="central-cartao-topo">
                      <Building2 size={18} aria-hidden="true" />
                      <h3 title={c.nome}>{c.nome}</h3>
                      {atual && <span className="central-aberto">aberto</span>}
                    </header>
                    <ul className="central-contagens">
                      {CONTAGENS.map(([chave, Icone, rotulo]) => {
                        const n = Number(c[chave]) || 0;
                        return (
                          <li key={chave}>
                            <button type="button" className={n > 0 ? 'tem' : ''} onClick={() => abrir(c.id, rotaDaContagem(chave))}>
                              <Icone size={15} aria-hidden="true" />
                              <span className="central-rotulo">{rotulo}</span>
                              <strong>{n}</strong>
                            </button>
                          </li>
                        );
                      })}
                    </ul>
                    <button type="button" className="central-abrir" onClick={() => abrir(c.id, '/painel')}>
                      Abrir painel <ArrowRight size={15} />
                    </button>
                  </article>
                );
              })}
            </div>
          )}
        </div>
      </main>
    </div>
  );
}
