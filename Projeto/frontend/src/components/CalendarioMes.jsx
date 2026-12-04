import React, { useState } from 'react';
import { ChevronLeft, ChevronRight } from 'lucide-react';
import { isoLocal } from '../utils/dependencias';

const SEMANA = ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'];
const MESES = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];

// Calendário de um mês por vez. permitido(iso) libera o dia; ocupados = Set de 'aaaa-mm-dd' (aparecem riscados).
export default function CalendarioMes({ inicio, fim, permitido, ocupados = new Set(), selecionado, onEscolher }) {
  const [mes, setMes] = useState(() => new Date(inicio.getFullYear(), inicio.getMonth(), 1));
  const primeiroMes = new Date(inicio.getFullYear(), inicio.getMonth(), 1);
  const ultimoMes = new Date(fim.getFullYear(), fim.getMonth(), 1);
  const diasNoMes = new Date(mes.getFullYear(), mes.getMonth() + 1, 0).getDate();
  const vazios = mes.getDay();

  return (
    <div className="cal">
      <div className="cal-topo">
        <button type="button" onClick={() => setMes(new Date(mes.getFullYear(), mes.getMonth() - 1, 1))} disabled={mes <= primeiroMes} aria-label="Mês anterior"><ChevronLeft size={18} /></button>
        <strong>{MESES[mes.getMonth()]} de {mes.getFullYear()}</strong>
        <button type="button" onClick={() => setMes(new Date(mes.getFullYear(), mes.getMonth() + 1, 1))} disabled={mes >= ultimoMes} aria-label="Próximo mês"><ChevronRight size={18} /></button>
      </div>
      <div className="cal-grade" role="grid">
        {SEMANA.map((d, i) => <span key={i} className="cal-semana">{d}</span>)}
        {Array.from({ length: vazios }, (_, i) => <span key={`v${i}`} />)}
        {Array.from({ length: diasNoMes }, (_, i) => {
          const iso = isoLocal(new Date(mes.getFullYear(), mes.getMonth(), i + 1));
          const ocupado = ocupados.has(iso);
          const livre = permitido(iso) && !ocupado;
          return (
            <button key={iso} type="button" disabled={!livre} onClick={() => onEscolher(iso)}
              className={`cal-dia${ocupado ? ' ocupado' : ''}${selecionado === iso ? ' escolhido' : ''}`}
              aria-label={`${i + 1} de ${MESES[mes.getMonth()]}${ocupado ? ', ocupado' : livre ? '' : ', indisponível'}`}
              aria-pressed={selecionado === iso}>
              {i + 1}
            </button>
          );
        })}
      </div>
      <div className="cal-legenda">
        <span><i className="cal-bola livre" /> Livre</span>
        <span><i className="cal-bola ocupado" /> Ocupado no seu bloco</span>
        <span><i className="cal-bola fora" /> Sem mudança</span>
      </div>
    </div>
  );
}
