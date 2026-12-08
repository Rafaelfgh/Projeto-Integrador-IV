import React, { useState, useEffect, useCallback, useMemo } from 'react';
import { Truck, Loader2, CalendarDays, CalendarX, Info, CalendarClock, AlertTriangle, CheckCircle2 } from 'lucide-react';
import Pagina from '../components/Pagina';
import JanelaDiaMudanca from '../components/JanelaDiaMudanca';
import ErroCarregamento from '../components/ErroCarregamento';
import Janela from '../components/Janela';
import { useAuth } from '../contexts/AuthContext';
import { supabase } from '../backend/supabaseClient';
import { isoLocal, dataLonga, dataCurta, DIAS_SEMANA } from '../utils/dependencias';
import { textoHorario, DIAS_ANTECEDENCIA_MAX } from '../utils/mudancas';
import { avisarMudancaOcorrencias } from '../hooks/useContadoresGestao';

const padrao = (t) => String(t ?? '').trim().toUpperCase(); // mesmo padrão do banco

// Morador: um cartão com o apartamento. Sem mudança → "Agendar"; agendada → dia + alterar/cancelar;
// revogada pela administração → selo vermelho, motivo e reagendar/cancelar.
export default function Mudanca() {
  const { currentUser } = useAuth();
  const cond = currentUser?.condominio_id;
  const bloco = padrao(currentUser?.bloco);
  const apto = padrao(currentUser?.apartamento);
  const unidade = `Bloco ${bloco} · Apto ${apto}`;
  const hojeIso = isoLocal(new Date());
  const { de, ate } = useMemo(() => {
    const h = new Date(); h.setHours(0, 0, 0, 0);
    const a = new Date(h); a.setDate(a.getDate() + DIAS_ANTECEDENCIA_MAX);
    return { de: isoLocal(h), ate: isoLocal(a) };
  }, []);

  const [config, setConfig] = useState(undefined);  // undefined = carregando; null = não configurado
  const [atual, setAtual] = useState(null);         // agendada (futura) ou revogada ainda não resolvida
  const [ocupados, setOcupados] = useState(new Set());
  const [erroCarga, setErroCarga] = useState(false);
  const [janela, setJanela] = useState(null);       // 'agendar' | 'alterar' | 'cancelar' | 'motivo'
  const [salvando, setSalvando] = useState(false);
  const [mensagem, setMensagem] = useState(null);
  const [erro, setErro] = useState(null);

  const carregar = useCallback(async () => {
    if (!cond) return;
    setErroCarga(false);
    const [cfg, mud, dias] = await Promise.all([
      supabase.from('mudanca_config').select('dias_semana, inicio, fim').eq('condominio_id', cond).maybeSingle(),
      supabase.from('mudancas').select('id, data, status, aviso_id, motivo_revogacao, revogada_em')
        .eq('condominio_id', cond).eq('bloco', bloco).eq('apartamento', apto)
        .or(`and(status.eq.agendada,data.gte.${hojeIso}),and(status.eq.revogada,dispensada_em.is.null)`)
        .order('created_at', { ascending: false }).limit(1).maybeSingle(),
      supabase.rpc('dias_ocupados_mudanca', { p_de: de, p_ate: ate }),
    ]);
    if (cfg.error || mud.error || dias.error) {
      console.error('Erro ao carregar mudanças:', cfg.error || mud.error || dias.error);
      setErroCarga(true);
      return;
    }
    setConfig(cfg.data || null);
    setAtual(mud.data || null);
    setOcupados(new Set(dias.data || []));
  }, [cond, bloco, apto, hojeIso, de, ate]);

  useEffect(() => { carregar(); }, [carregar]);

  // Confirmar um dia (agendar, reagendar ou alterar). Devolve a mensagem de erro, se houver.
  const escolherDia = async (iso) => {
    const { error } = janela === 'alterar'
      ? await supabase.rpc('alterar_mudanca', { p_id: atual.id, p_data: iso })
      : await supabase.rpc('agendar_mudanca', { p_data: iso });
    if (error) { if (error.hint === 'ocupado') carregar(); return error.message; }
    setJanela(null);
    setMensagem(janela === 'alterar' ? 'Dia alterado. O síndico foi avisado.' : 'Mudança agendada. O síndico foi avisado.');
    carregar();
    avisarMudancaOcorrencias(); // atualiza a bolinha do menu
    return null;
  };

  const cancelar = async () => {
    setSalvando(true);
    const { error } = await supabase.rpc('cancelar_mudanca', { p_id: atual.id });
    setSalvando(false);
    setJanela(null);
    setErro(error ? error.message : null);
    setMensagem(!error && atual.status !== 'revogada' ? 'Mudança cancelada.' : null);
    carregar();
    avisarMudancaOcorrencias();
  };

  const horario = config ? textoHorario(config.inicio, config.fim) : '';
  const revogada = atual?.status === 'revogada';

  return (
    <Pagina titulo="Mudança" subtitulo="Avise o condomínio do dia da sua mudança">
      <div className="mud-container">
        {erroCarga ? <ErroCarregamento onTentar={carregar} />
          : config === undefined ? <p className="mud-texto"><Loader2 size={16} className="janela-girando" /> Carregando…</p>
          : config === null ? (
            <div className="mud-cartao"><Info size={18} /><p className="mud-texto">Agendamento de mudança ainda não liberado pela administração.</p></div>
          ) : (
            <article className={`rv-dep mud-card${revogada ? ' mud-card-revogada' : atual ? ' mud-card-agendada' : ''}`}>
              <div className="rv-dep-topo">
                <span className="rv-dep-icone"><Truck size={18} /></span>
                <div className="rv-dep-textos">
                  <h3>{unidade}</h3>
                  <p>Mudanças {horario}</p>
                </div>
                {revogada && <span className="mud-selo revogado"><AlertTriangle size={13} /> Revogado</span>}
                {atual && !revogada && <span className="mud-selo avisado"><CheckCircle2 size={13} /> Agendada</span>}
              </div>

              {!atual && (
                <>
                  <div className="rv-dep-dias">
                    {DIAS_SEMANA.map(s => <span key={s.n} className={config.dias_semana.includes(s.n) ? 'aberto' : ''} title={s.longo}>{s.curto}</span>)}
                  </div>
                  <p className="rv-dep-horarios">Escolha o dia; um dia ocupado vale para o bloco inteiro.</p>
                  <button type="button" className="btn-hab rv-dep-btn" onClick={() => { setMensagem(null); setJanela('agendar'); }}>
                    <CalendarDays size={15} /> Agendar
                  </button>
                </>
              )}

              {atual && !revogada && (
                <>
                  <div className="mud-dia-marcado">
                    <span className="rv-escolha-dia">{dataLonga(atual.data)}</span>
                    <small>{atual.aviso_id ? 'O síndico já avisou o condomínio no mural.' : 'O síndico foi avisado e anuncia no mural quando quiser.'}</small>
                  </div>
                  <div className="mud-acoes">
                    <button type="button" className="btn-hab rv-dep-btn" onClick={() => { setMensagem(null); setJanela('alterar'); }}>
                      <CalendarClock size={15} /> Alterar dia
                    </button>
                    <button type="button" className="adm-btn adm-btn-perigo" onClick={() => setJanela('cancelar')}><CalendarX size={15} /> Cancelar</button>
                  </div>
                </>
              )}

              {revogada && (
                <>
                  <div className="mud-dia-marcado">
                    <span className="rv-escolha-dia">{dataLonga(atual.data)}</span>
                    <small>A administração revogou esta mudança.</small>
                  </div>
                  <button type="button" className="btn-hab rv-dep-btn" onClick={() => setJanela('motivo')}>
                    <Info size={15} /> Ver motivo e reagendar
                  </button>
                </>
              )}
            </article>
          )}
        {mensagem && <div className="mud-ok" role="status">{mensagem}</div>}
        {erro && <div className="adm-erro" role="alert">{erro}</div>}
      </div>

      {(janela === 'agendar' || janela === 'alterar') && (
        <JanelaDiaMudanca
          titulo={janela === 'alterar' ? 'Alterar o dia da mudança' : revogada ? 'Reagendar mudança' : 'Agendar mudança'}
          unidade={unidade} config={config} ocupados={ocupados}
          diaAtual={janela === 'alterar' ? atual?.data : null}
          onConfirmar={escolherDia} onFechar={() => setJanela(null)} />
      )}

      {janela === 'motivo' && (
        <Janela icone={AlertTriangle} tom="perigo" titulo="Mudança revogada" subtitulo={`${unidade} · ${dataLonga(atual.data)}`}
          largura="pequena" bloqueada={salvando} onFechar={() => setJanela(null)}
          rodape={<>
            <button type="button" className="janela-btn janela-btn-perigo" onClick={cancelar} disabled={salvando}>
              {salvando ? <Loader2 size={16} className="janela-girando" /> : <CalendarX size={16} />} Cancelar mudança
            </button>
            <button type="button" className="janela-btn janela-btn-pri" onClick={() => setJanela('agendar')} disabled={salvando}>
              <CalendarDays size={16} /> Reagendar
            </button>
          </>}>
          <span className="janela-rotulo">Motivo informado pela administração</span>
          <p className="mud-motivo">{atual.motivo_revogacao}</p>
          {atual.revogada_em && <p className="janela-ajuda">Revogada em {dataCurta(isoLocal(new Date(atual.revogada_em)))}.</p>}
        </Janela>
      )}

      {janela === 'cancelar' && (
        <Janela icone={CalendarX} tom="perigo" titulo="Cancelar mudança" subtitulo={`${unidade} · ${dataLonga(atual.data)}`}
          largura="pequena" bloqueada={salvando} onFechar={() => setJanela(null)}
          rodape={<>
            <button type="button" className="janela-btn janela-btn-sec btn-cancelar" onClick={() => setJanela(null)} disabled={salvando}>Voltar</button>
            <button type="button" className="janela-btn janela-btn-perigo" onClick={cancelar} disabled={salvando}>
              {salvando ? <><Loader2 size={16} className="janela-girando" /> Cancelando...</> : 'Cancelar mudança'}
            </button>
          </>}>
          <p className="janela-texto">O dia fica livre para outros moradores do bloco.{atual.aviso_id ? ' O aviso no mural é retirado.' : ''}</p>
        </Janela>
      )}
    </Pagina>
  );
}
