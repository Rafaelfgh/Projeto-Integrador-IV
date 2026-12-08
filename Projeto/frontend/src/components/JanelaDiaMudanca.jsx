import React, { useState, useMemo } from 'react';
import { CalendarDays, ChevronLeft, ChevronRight, Loader2, CalendarCheck, Truck } from 'lucide-react';
import Janela from './Janela';
import { isoLocal, dataLonga } from '../utils/dependencias';
import { diaPermitido, textoHorario, DIAS_ANTECEDENCIA_MAX } from '../utils/mudancas';

const NOMES_SEMANA = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'];

// Janela para escolher o dia da mudança (mesmo calendário das Reservas).
// ocupados: Set de 'aaaa-mm-dd' já ocupados no bloco; diaAtual: o dia já agendado (ao alterar).
export default function JanelaDiaMudanca({ titulo, unidade, config, ocupados, diaAtual = null, onConfirmar, onFechar }) {
  const hoje = useMemo(() => { const d = new Date(); d.setHours(0, 0, 0, 0); return d; }, []);
  const hojeIso = isoLocal(hoje);
  const limite = useMemo(() => { const d = new Date(hoje); d.setDate(d.getDate() + DIAS_ANTECEDENCIA_MAX); return d; }, [hoje]);
  const [mes, setMes] = useState(() => new Date(hoje.getFullYear(), hoje.getMonth(), 1));
  const [dia, setDia] = useState(null);
  const [enviando, setEnviando] = useState(false);
  const [erro, setErro] = useState(null);

  const situacao = (d) => {
    const iso = isoLocal(d);
    if (iso === diaAtual) return 'atual';
    if (d <= hoje || d > limite) return 'fora';
    if (!config.dias_semana.includes(d.getDay())) return 'fechado';
    if (ocupados.has(iso)) return 'lotado';
    return diaPermitido(iso, config, hojeIso) ? 'livre' : 'fora';
  };

  const celulas = useMemo(() => {
    const primeiro = new Date(mes);
    const inicio = new Date(primeiro); inicio.setDate(1 - primeiro.getDay());
    const diasNoMes = new Date(primeiro.getFullYear(), primeiro.getMonth() + 1, 0).getDate();
    const total = Math.ceil((primeiro.getDay() + diasNoMes) / 7) * 7;
    return Array.from({ length: total }, (_, i) => { const d = new Date(inicio); d.setDate(inicio.getDate() + i); return d; });
  }, [mes]);
  const podeVoltar = mes > new Date(hoje.getFullYear(), hoje.getMonth(), 1);
  const podeAvancar = new Date(mes.getFullYear(), mes.getMonth() + 1, 1) <= limite;

  const confirmar = async () => {
    if (!dia || enviando) return;
    setEnviando(true);
    setErro(null);
    const falha = await onConfirmar(dia);
    setEnviando(false);
    if (falha) setErro(falha);
  };

  return (
    <Janela
      icone={Truck}
      titulo={titulo}
      subtitulo={`${unidade} · mudanças ${textoHorario(config.inicio, config.fim)}`}
      largura="grande"
      bloqueada={enviando}
      onFechar={onFechar}
      rodape={<>
        <button type="button" className="janela-btn janela-btn-sec btn-cancelar" onClick={onFechar} disabled={enviando}>Voltar</button>
        <button type="button" className="janela-btn janela-btn-pri" onClick={confirmar} disabled={!dia || enviando}>
          {enviando ? <><Loader2 size={16} className="janela-girando" /> Salvando...</> : <><CalendarCheck size={16} /> Confirmar dia</>}
        </button>
      </>}
    >
      <div className="rv-cal">
        <div className="rv-cal-topo">
          <button type="button" onClick={() => setMes(new Date(mes.getFullYear(), mes.getMonth() - 1, 1))} disabled={!podeVoltar} aria-label="Mês anterior"><ChevronLeft size={18} /></button>
          <strong>{(() => { const t = mes.toLocaleDateString('pt-BR', { month: 'long', year: 'numeric' }); return t.charAt(0).toUpperCase() + t.slice(1); })()}</strong>
          <button type="button" onClick={() => setMes(new Date(mes.getFullYear(), mes.getMonth() + 1, 1))} disabled={!podeAvancar} aria-label="Próximo mês"><ChevronRight size={18} /></button>
        </div>
        <div className="rv-cal-grade">
          {NOMES_SEMANA.map(n => <span key={n} className="rv-cal-semana">{n}</span>)}
          {celulas.map(d => {
            const iso = isoLocal(d);
            const doMes = d.getMonth() === mes.getMonth();
            const sit = situacao(d);
            return (
              <button key={iso} type="button"
                className={`rv-dia rv-dia-${sit === 'atual' ? 'lotado' : sit}${doMes ? '' : ' rv-dia-outro'}${dia === iso ? ' rv-dia-escolhido' : ''}${sit === 'atual' ? ' mud-dia-atual' : ''}`}
                disabled={sit !== 'livre' || !doMes}
                onClick={() => { setDia(iso); setErro(null); }}
                title={sit === 'fechado' ? 'Sem mudança neste dia da semana' : sit === 'lotado' ? 'Ocupado no seu bloco' : sit === 'atual' ? 'Dia atual da sua mudança' : undefined}>
                {doMes ? d.getDate() : ''}
              </button>
            );
          })}
        </div>
        <div className="rv-legenda">
          <span><i className="rv-leg-livre" />Disponível</span>
          <span><i className="rv-leg-lotado" />Ocupado no seu bloco</span>
          <span><i className="rv-leg-fechado" />Sem mudança</span>
        </div>
      </div>
      {dia && (
        <div className="rv-escolha">
          <span className="rv-escolha-dia">{dataLonga(dia)}</span>
          <p className="rv-escolha-texto"><CalendarDays size={15} /> Mudança {textoHorario(config.inicio, config.fim)}. O síndico é avisado.</p>
        </div>
      )}
      {erro && <p className="janela-erro" role="alert">{erro}</p>}
    </Janela>
  );
}
