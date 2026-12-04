import React, { useState, useEffect, useCallback } from 'react';
import { useNavigate } from 'react-router-dom';
import { Truck, Loader2, Megaphone, CheckCircle2, Settings, Inbox } from 'lucide-react';
import Pagina from '../components/Pagina';
import ErroCarregamento from '../components/ErroCarregamento';
import Janela from '../components/Janela';
import { useAuth } from '../contexts/AuthContext';
import { supabase } from '../backend/supabaseClient';
import { isoLocal } from '../utils/dependencias';
import { textoHorario } from '../utils/mudancas';
import { avisarMudancaOcorrencias } from '../hooks/useContadoresGestao';

const dataLonga = (iso) => new Date(`${iso}T12:00:00`).toLocaleDateString('pt-BR', { weekday: 'long', day: '2-digit', month: '2-digit' });
const dataCurta = (iso) => new Date(`${iso}T12:00:00`).toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' });

// Síndico / Master: próximas mudanças e o aviso pronto para o mural
export default function MudancasSindico() {
  const { currentUser } = useAuth();
  const navigate = useNavigate();
  const cond = currentUser?.condominio_id;
  const [config, setConfig] = useState(undefined);
  const [lista, setLista] = useState(null);
  const [nomes, setNomes] = useState({});
  const [erroCarga, setErroCarga] = useState(false);
  const [anunciar, setAnunciar] = useState(null);
  const [salvando, setSalvando] = useState(false);
  const [erro, setErro] = useState(null);

  const carregar = useCallback(async () => {
    if (!cond) return;
    setErroCarga(false);
    const [cfg, mud] = await Promise.all([
      supabase.from('mudanca_config').select('dias_semana, inicio, fim').eq('condominio_id', cond).maybeSingle(),
      supabase.from('mudancas').select('id, bloco, apartamento, data, aviso_id, morador_id')
        .eq('condominio_id', cond).eq('status', 'agendada').gte('data', isoLocal(new Date())).order('data'),
    ]);
    if (cfg.error || mud.error) { setErroCarga(true); return; }
    setConfig(cfg.data || null);
    setLista(mud.data || []);
    const ids = [...new Set((mud.data || []).map(m => m.morador_id).filter(Boolean))];
    if (ids.length) {
      const { data } = await supabase.rpc('nomes_moradores', { p_ids: ids });
      setNomes(Object.fromEntries((data || []).map(n => [n.id, n.nome])));
    }
  }, [cond]);

  useEffect(() => { carregar(); }, [carregar]);

  // Mudança de hoje cujo horário já terminou: não dá mais para anunciar (o banco também recusa)
  const horarioEncerrado = (m) => {
    if (!config || m.data !== isoLocal(new Date())) return false;
    const agora = new Date();
    const hhmm = `${String(agora.getHours()).padStart(2, '0')}:${String(agora.getMinutes()).padStart(2, '0')}`;
    return hhmm >= config.fim.slice(0, 5);
  };

  const textoAviso = (m) => `Mudança no Bloco ${m.bloco} em ${dataCurta(m.data)}${config ? `, ${textoHorario(config.inicio, config.fim)}` : ''}: o elevador de serviço estará em uso.`;

  const publicar = async () => {
    setSalvando(true);
    setErro(null);
    const { error } = await supabase.rpc('avisar_mudanca', { p_id: anunciar.id });
    setSalvando(false);
    setAnunciar(null);
    if (error) setErro(error.message);
    avisarMudancaOcorrencias(); // atualiza a bolinha do menu
    carregar();
  };

  return (
    <Pagina titulo="Mudanças" subtitulo="Próximas mudanças do condomínio">
      <div className="mud-container">
        {config === null && (
          <div className="mud-cartao"><Settings size={18} />
            <p className="mud-paragrafo">Os moradores ainda não podem agendar: defina os dias e o horário em{' '}
              <button type="button" className="av-link" onClick={() => navigate('/administracao/mudancas')}>Administração → Mudanças</button>.</p>
          </div>
        )}
        {erro && <div className="adm-erro" role="alert">{erro}</div>}
        {erroCarga ? <ErroCarregamento onTentar={carregar} />
          : lista === null ? <p className="mud-texto"><Loader2 size={16} className="janela-girando" /> Carregando…</p>
          : lista.length === 0 ? <div className="mud-vazio"><Inbox size={28} /><p>Nenhuma mudança agendada.</p></div>
          : (
            <ul className="mud-lista">
              {lista.map(m => (
                <li key={m.id} className="mud-item">
                  <div className="mud-data"><Truck size={18} /><strong>{dataLonga(m.data)}</strong></div>
                  <div className="mud-quem">
                    <span>Bloco {m.bloco} · Apto {m.apartamento}</span>
                    <small>{nomes[m.morador_id] || 'Morador'}</small>
                  </div>
                  {m.aviso_id
                    ? <span className="mud-selo avisado"><CheckCircle2 size={13} /> Avisado</span>
                    : horarioEncerrado(m) ? <span className="mud-selo encerrado">Horário encerrado</span>
                    : <span className="mud-selo">Não avisado</span>}
                  {!m.aviso_id && !horarioEncerrado(m) && (
                    <button type="button" className="adm-btn" onClick={() => setAnunciar(m)}><Megaphone size={15} /> Avisar no mural</button>
                  )}
                </li>
              ))}
            </ul>
          )}
      </div>

      {anunciar && (
        <Janela icone={Megaphone} titulo="Avisar no mural" subtitulo="Todos os moradores e funcionários recebem o aviso." largura="pequena"
          bloqueada={salvando} onFechar={() => setAnunciar(null)}
          rodape={<>
            <button type="button" className="janela-btn janela-btn-sec btn-cancelar" onClick={() => setAnunciar(null)} disabled={salvando}>Cancelar</button>
            <button type="button" className="janela-btn janela-btn-pri" onClick={publicar} disabled={salvando}>
              {salvando ? <><Loader2 size={16} className="janela-girando" /> Publicando...</> : 'Publicar no mural'}
            </button>
          </>}>
          <p className="janela-texto">«{textoAviso(anunciar)}»</p>
          <p className="janela-ajuda">O aviso não diz o apartamento e sai do mural no fim do dia da mudança. Se o morador cancelar, ele sai na hora.</p>
        </Janela>
      )}
    </Pagina>
  );
}
