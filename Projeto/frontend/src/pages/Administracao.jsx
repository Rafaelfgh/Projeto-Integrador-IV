import React, { useState, useEffect, useCallback } from 'react';
import { useNavigate } from 'react-router-dom';
import { Menu, Shield, ShieldOff, Loader2, Search, Home, AtSign, Phone, Mail, UserCheck, IdCard } from 'lucide-react';
import Sidebar from '../components/Sidebar';
import NotificationMenu from '../components/NotificationMenu';
import ContextBanner from '../components/ContextBanner';
import AvatarUsuario from '../components/AvatarUsuario';
import AbasAdministracao from '../components/AbasAdministracao';
import SeletorUnidade from '../components/SeletorUnidade';
import ErroCarregamento from '../components/ErroCarregamento';
import Janela from '../components/Janela';
import { useAuth } from '../contexts/AuthContext';
import { supabase } from '../backend/supabaseClient';
import { VAZIO_UNIDADE, apartamentoEscolhido, descreverUnidade } from '../utils/unidades';
import { normalizarUsuario, usuarioValido, documentoParaExibir } from '../utils/gestor';
import './Dashboard.css';

// Erros do banco em texto claro
const mensagemDoErro = (error) =>
  error?.hint === 'ja_tem_sindico'
    ? 'Este condomínio já tem síndico. Revogue o atual antes de nomear outro.'
    : error?.message || 'Algo deu errado. Tente de novo.';

// Administração → Síndico: quem é o síndico; o Master nomeia (morador ou gestor de condomínios) e revoga.
// Para o síndico esta subtela é só leitura.
export default function Administracao() {
  const { currentUser } = useAuth();
  const navigate = useNavigate();
  const cond = currentUser?.condominio_id;
  const ehMaster = currentUser?.role === 'MASTER';
  const [sidebarOpen, setSidebarOpen] = useState(false);

  const [sindico, setSindico] = useState(null); // { tipo, nome, ... } ou null
  const [carregando, setCarregando] = useState(true);
  const [erroCarga, setErroCarga] = useState(false);

  // Nomear
  const [modo, setModo] = useState('morador'); // 'morador' | 'gestor'
  const [blocos, setBlocos] = useState([]);
  const [unidade, setUnidade] = useState(VAZIO_UNIDADE);
  const [moradoresApto, setMoradoresApto] = useState(null); // null = ainda não escolheu o apartamento
  const [arroba, setArroba] = useState('');
  const [gestorAchado, setGestorAchado] = useState(undefined); // undefined = não buscou; null = não achou
  const [buscando, setBuscando] = useState(false);
  const [confirmar, setConfirmar] = useState(null); // { acao: 'nomear'|'revogar', alvo }
  const [salvando, setSalvando] = useState(false);
  const [erro, setErro] = useState(null);

  const carregar = useCallback(async () => {
    if (!cond) return;
    setCarregando(true);
    setErroCarga(false);
    try {
      const { data: g, error } = await supabase.from('Gestao_Sindicos')
        .select('sindico_id, tipo').eq('condominio_id', cond).eq('ativo', true).maybeSingle();
      if (error) throw error;
      if (!g) {
        setSindico(null);
      } else if (g.tipo === 'profissional') {
        const { data: p, error: e2 } = await supabase.from('sindicos_profissionais')
          .select('nome, usuario, foto, telefone, email, tipo_documento, documento').eq('id', g.sindico_id).maybeSingle();
        if (e2) throw e2;
        setSindico({ tipo: 'profissional', nome: p?.nome || 'Gestor de condomínios', ...p });
      } else {
        const { data: m, error: e2 } = await supabase.from('Moradores')
          .select('nome, bloco, apartamento, telefone').eq('id', g.sindico_id).maybeSingle();
        if (e2) throw e2;
        setSindico({ tipo: 'morador', nome: m?.nome || 'Morador', ...m });
      }
    } catch (falha) {
      console.error('Erro ao carregar o síndico:', falha);
      setErroCarga(true);
    } finally {
      setCarregando(false);
    }
  }, [cond]);

  useEffect(() => { carregar(); }, [carregar]);

  useEffect(() => {
    if (!cond || !ehMaster) return undefined;
    let ativo = true;
    supabase.rpc('blocos_do_condominio', { p_condominio_id: cond }).then(({ data }) => { if (ativo) setBlocos(data || []); });
    return () => { ativo = false; };
  }, [cond, ehMaster]);

  // Escolheu o apartamento: lista os moradores ativos dele
  const apto = apartamentoEscolhido(unidade);
  useEffect(() => {
    if (!apto || !cond) return undefined;
    let ativo = true;
    supabase.from('Moradores').select('id, nome, telefone, bloco, apartamento')
      .eq('condominio_id', cond).eq('status', 'ATIVO').eq('bloco', unidade.bloco).eq('apartamento', apto).order('nome')
      .then(({ data, error }) => {
        if (error) console.error('Erro ao buscar moradores:', error);
        if (ativo) setMoradoresApto(data || []);
      });
    return () => { ativo = false; };
  }, [apto, unidade.bloco, cond]);

  const mudarUnidade = (nova) => { setUnidade(nova); setMoradoresApto(null); };

  const buscarGestor = async (e) => {
    e.preventDefault();
    setErro(null);
    if (!usuarioValido(arroba)) return setErro('Digite o @ do gestor (de 3 a 30 caracteres).');
    setBuscando(true);
    const { data, error } = await supabase.rpc('buscar_sindico_profissional', { p_usuario: arroba });
    setBuscando(false);
    if (error) return setErro(mensagemDoErro(error));
    setGestorAchado(data || null);
  };

  const executar = async () => {
    if (!confirmar || salvando) return;
    setSalvando(true);
    setErro(null);
    const { acao, alvo } = confirmar;
    const { error } = acao === 'revogar'
      ? await supabase.rpc('revogar_sindico', { p_condominio: cond })
      : alvo.tipo === 'profissional'
        ? await supabase.rpc('nomear_sindico', { p_condominio: cond, p_usuario: alvo.usuario })
        : await supabase.rpc('nomear_sindico', { p_condominio: cond, p_morador_id: alvo.id });
    setSalvando(false);
    setConfirmar(null);
    if (error) return setErro(mensagemDoErro(error));
    setUnidade(VAZIO_UNIDADE); setMoradoresApto(null); setArroba(''); setGestorAchado(undefined);
    carregar();
  };

  const fichaGestor = (g) => (
    <div className="adm-pessoa">
      <AvatarUsuario nome={g.nome} foto={g.foto} tamanho={48} />
      <div>
        <strong>{g.nome}</strong>
        <span><AtSign size={13} /> {g.usuario}</span>
        {g.telefone && <span><Phone size={13} /> {g.telefone}</span>}
        {g.email && <span><Mail size={13} /> {g.email}</span>}
        {g.documento && <span><IdCard size={13} /> {documentoParaExibir(g.tipo_documento, g.documento, { ocultar: true })}</span>}
      </div>
    </div>
  );

  return (
    <div className="dashboard-layout">
      {sidebarOpen && <div className="sidebar-overlay" onClick={() => setSidebarOpen(false)} />}
      <Sidebar sidebarOpen={sidebarOpen} setSidebarOpen={setSidebarOpen} />

      <main className="main-content">
        <header className="main-header" style={{ borderBottom: 'none' }}>
          <div className="header-left">
            <button className="mobile-menu-btn" onClick={() => setSidebarOpen(true)}><Menu size={20} /></button>
            <div className="header-breadcrumbs">
              <h2 className="header-title">Administração</h2>
              <p className="header-date">Síndico, blocos, dependências e funcionários do condomínio</p>
            </div>
          </div>
          <div className="header-right">
            <NotificationMenu />
            <div onClick={() => navigate('/perfil')} style={{ display: 'flex', alignItems: 'center', borderLeft: '1px solid #e2e8f0', paddingLeft: '1rem', cursor: 'pointer' }}>
              <AvatarUsuario nome={currentUser?.name} foto={currentUser?.foto} tamanho={36} />
            </div>
          </div>
        </header>

        <ContextBanner />

        <div className="dashboard-content-scroll">
          <AbasAdministracao ativa="sindico" />
          <div className="adm-container">
            {erro && <div className="adm-erro" role="alert">{erro}</div>}

            <section className="adm-cartao">
              <h3 className="adm-titulo"><Shield size={17} /> Síndico atual</h3>
              {carregando ? (
                <p className="adm-texto"><Loader2 size={16} className="janela-girando" /> Carregando…</p>
              ) : erroCarga ? (
                <ErroCarregamento onTentar={carregar} />
              ) : !sindico ? (
                <p className="adm-texto">Este condomínio está sem síndico.{ehMaster ? ' Nomeie um abaixo.' : ''}</p>
              ) : (
                <>
                  {sindico.tipo === 'profissional' ? (
                    <>
                      <span className="adm-selo">Gestor de condomínios</span>
                      {fichaGestor(sindico)}
                    </>
                  ) : (
                    <>
                      <span className="adm-selo">Morador</span>
                      <div className="adm-pessoa">
                        <AvatarUsuario nome={sindico.nome} tamanho={48} />
                        <div>
                          <strong>{sindico.nome}</strong>
                          {sindico.apartamento && <span><Home size={13} /> {descreverUnidade(sindico.bloco, sindico.apartamento)}</span>}
                          {sindico.telefone && <span><Phone size={13} /> {sindico.telefone}</span>}
                        </div>
                      </div>
                    </>
                  )}
                  {ehMaster && (
                    <button type="button" className="adm-btn adm-btn-perigo" onClick={() => setConfirmar({ acao: 'revogar', alvo: sindico })}>
                      <ShieldOff size={15} /> Revogar síndico
                    </button>
                  )}
                </>
              )}
              {!ehMaster && <p className="adm-nota">Só o Master do condomínio nomeia ou revoga o síndico.</p>}
            </section>

            {ehMaster && !carregando && !erroCarga && !sindico && (
              <section className="adm-cartao">
                <h3 className="adm-titulo"><UserCheck size={17} /> Nomear síndico</h3>
                <div className="adm-modos" role="tablist">
                  <button type="button" role="tab" aria-selected={modo === 'morador'} className={modo === 'morador' ? 'ativa' : ''} onClick={() => { setModo('morador'); setErro(null); }}>Um morador</button>
                  <button type="button" role="tab" aria-selected={modo === 'gestor'} className={modo === 'gestor' ? 'ativa' : ''} onClick={() => { setModo('gestor'); setErro(null); }}>Gestor de condomínios</button>
                </div>

                {modo === 'morador' ? (
                  <>
                    <p className="adm-texto">Escolha o apartamento e depois o morador.</p>
                    {blocos.length === 0 ? (
                      <p className="adm-nota">Cadastre os blocos do condomínio primeiro (aba Blocos).</p>
                    ) : (
                      <div className="adm-unidade">
                        <SeletorUnidade blocos={blocos} valor={unidade} onChange={mudarUnidade} idBase="nomear-sindico"
                          classes={{ grupo: 'adm-campo', rotulo: 'adm-rotulo', select: 'adm-select' }} />
                      </div>
                    )}
                    {moradoresApto && (moradoresApto.length === 0 ? (
                      <p className="adm-nota">Nenhum morador ativo neste apartamento.</p>
                    ) : (
                      <ul className="adm-lista">
                        {moradoresApto.map(m => (
                          <li key={m.id}>
                            <span><strong>{m.nome}</strong>{m.telefone && <small>{m.telefone}</small>}</span>
                            <button type="button" className="adm-btn" onClick={() => setConfirmar({ acao: 'nomear', alvo: { ...m, tipo: 'morador' } })}>
                              <Shield size={15} /> Nomear
                            </button>
                          </li>
                        ))}
                      </ul>
                    ))}
                  </>
                ) : (
                  <>
                    <p className="adm-texto">Peça ao gestor o @ dele (ele cria a conta em "Sou gestor de condomínios", na tela de login).</p>
                    <form className="adm-busca" onSubmit={buscarGestor}>
                      <div className="adm-arroba">
                        <AtSign size={16} aria-hidden="true" />
                        <input value={arroba} onChange={(e) => { setArroba(normalizarUsuario(e.target.value)); setGestorAchado(undefined); }}
                          placeholder="usuario.do.gestor" aria-label="@ do gestor" maxLength={30} />
                      </div>
                      <button type="submit" className="adm-btn" disabled={buscando}>
                        {buscando ? <Loader2 size={15} className="janela-girando" /> : <Search size={15} />} Buscar
                      </button>
                    </form>
                    {gestorAchado === null && <p className="adm-nota">Nenhum gestor com esse @.</p>}
                    {gestorAchado && (
                      <div className="adm-achado">
                        {fichaGestor(gestorAchado)}
                        <button type="button" className="adm-btn" onClick={() => setConfirmar({ acao: 'nomear', alvo: { ...gestorAchado, tipo: 'profissional' } })}>
                          <Shield size={15} /> Confirmar e nomear
                        </button>
                      </div>
                    )}
                  </>
                )}
              </section>
            )}
          </div>
        </div>
      </main>

      {confirmar && (
        <Janela
          icone={confirmar.acao === 'revogar' ? ShieldOff : Shield}
          tom={confirmar.acao === 'revogar' ? 'perigo' : 'padrao'}
          titulo={confirmar.acao === 'revogar' ? 'Revogar síndico' : 'Nomear síndico'}
          subtitulo={confirmar.alvo.nome}
          largura="pequena"
          bloqueada={salvando}
          onFechar={() => setConfirmar(null)}
          rodape={<>
            <button type="button" className="janela-btn janela-btn-sec btn-cancelar" onClick={() => setConfirmar(null)} disabled={salvando}>Cancelar</button>
            <button type="button" className={`janela-btn ${confirmar.acao === 'revogar' ? 'janela-btn-perigo' : 'janela-btn-pri'}`} onClick={executar} disabled={salvando}>
              {salvando ? <><Loader2 size={16} className="janela-girando" /> Salvando...</> : confirmar.acao === 'revogar' ? 'Revogar' : 'Nomear'}
            </button>
          </>}
        >
          <p className="janela-texto">
            {confirmar.acao === 'revogar'
              ? <>Ele perde o acesso à gestão deste condomínio. <strong>Os recados que ele enviou aos funcionários ficam encerrados:</strong> continuam visíveis, mas ninguém pode mais responder.</>
              : <>O síndico acompanha ocorrências e reclamações, encaminha tarefas, publica avisos e administra blocos, dependências e funcionários. <strong>Só pode haver um síndico por vez.</strong></>}
          </p>
        </Janela>
      )}
    </div>
  );
}
