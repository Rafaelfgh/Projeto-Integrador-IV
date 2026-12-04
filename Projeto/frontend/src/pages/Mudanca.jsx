import React, { useState, useEffect, useCallback, useMemo } from 'react';
import { Truck, Loader2, CalendarCheck, CalendarX, Info } from 'lucide-react';
import Pagina from '../components/Pagina';
import CalendarioMes from '../components/CalendarioMes';
import ErroCarregamento from '../components/ErroCarregamento';
import Janela from '../components/Janela';
import { useAuth } from '../contexts/AuthContext';
import { supabase } from '../backend/supabaseClient';
import { isoLocal } from '../utils/dependencias';
import { diaPermitido, textoHorario, DIAS_ANTECEDENCIA_MAX } from '../utils/mudancas';

const padrao = (t) => String(t ?? '').trim().toUpperCase(); // mesmo padrão do banco
const dataLonga = (iso) => new Date(`${iso}T12:00:00`).toLocaleDateString('pt-BR', { weekday: 'long', day: '2-digit', month: '2-digit', year: 'numeric' });

// Morador: agenda o dia da mudança (o horário é o definido pela administração)
export default function Mudanca() {
  const { currentUser } = useAuth();
  const cond = currentUser?.condominio_id;
  const hoje = useMemo(() => { const d = new Date(); d.setHours(0, 0, 0, 0); return d; }, []);
  const hojeIso = isoLocal(hoje);
  const amanha = useMemo(() => new Date(hoje.getTime() + 864e5), [hoje]);
  const limite = useMemo(() => new Date(hoje.getTime() + DIAS_ANTECEDENCIA_MAX * 864e5), [hoje]);

  const [config, setConfig] = useState(undefined);  // undefined = carregando; null = não configurado
  const [minha, setMinha] = useState(null);         // mudança agendada do apartamento
  const [ocupados, setOcupados] = useState(new Set());
  const [erroCarga, setErroCarga] = useState(false);
  const [escolhido, setEscolhido] = useState(null);
  const [confirmar, setConfirmar] = useState(null); // 'agendar' | 'cancelar'
  const [salvando, setSalvando] = useState(false);
  const [erro, setErro] = useState(null);

  const carregar = useCallback(async () => {
    if (!cond) return;
    setErroCarga(false);
    const [cfg, mud, dias] = await Promise.all([
      supabase.from('mudanca_config').select('dias_semana, inicio, fim').eq('condominio_id', cond).maybeSingle(),
      supabase.from('mudancas').select('id, data, aviso_id').eq('condominio_id', cond).eq('status', 'agendada')
        .eq('bloco', padrao(currentUser.bloco)).eq('apartamento', padrao(currentUser.apartamento))
        .gte('data', hojeIso).order('data').limit(1).maybeSingle(),
      supabase.rpc('dias_ocupados_mudanca', { p_de: isoLocal(amanha), p_ate: isoLocal(limite) }),
    ]);
    if (cfg.error || mud.error || dias.error) {
      console.error('Erro ao carregar mudanças:', cfg.error || mud.error || dias.error);
      setErroCarga(true);
      return;
    }
    setConfig(cfg.data || null);
    setMinha(mud.data || null);
    setOcupados(new Set(dias.data || []));
  }, [cond, currentUser?.bloco, currentUser?.apartamento, hojeIso, amanha, limite]);

  useEffect(() => { carregar(); }, [carregar]);

  const executar = async () => {
    setSalvando(true);
    setErro(null);
    const { error } = confirmar === 'agendar'
      ? await supabase.rpc('agendar_mudanca', { p_data: escolhido })
      : await supabase.rpc('cancelar_mudanca', { p_id: minha.id });
    setSalvando(false);
    setConfirmar(null);
    if (error) setErro(error.message);
    setEscolhido(null);
    carregar();
  };

  const horario = config ? textoHorario(config.inicio, config.fim) : '';

  return (
    <Pagina titulo="Mudança" subtitulo="Avise o condomínio do dia da sua mudança">
      <div className="mud-container">
        {erroCarga ? <ErroCarregamento onTentar={carregar} />
          : config === undefined ? <p className="mud-texto"><Loader2 size={16} className="janela-girando" /> Carregando…</p>
          : config === null ? (
            <div className="mud-cartao"><Info size={18} /><p className="mud-texto">Agendamento de mudança ainda não liberado pela administração.</p></div>
          ) : minha ? (
            <div className="mud-cartao mud-agendada">
              <CalendarCheck size={22} />
              <div>
                <h3>Sua mudança está agendada</h3>
                <p className="mud-texto"><strong>{dataLonga(minha.data)}</strong>, {horario}.</p>
                <p className="mud-nota">{minha.aviso_id ? 'O síndico já avisou o condomínio no mural.' : 'O síndico foi avisado e anuncia no mural quando quiser.'}</p>
                <button type="button" className="adm-btn adm-btn-perigo" onClick={() => setConfirmar('cancelar')}><CalendarX size={15} /> Cancelar mudança</button>
              </div>
            </div>
          ) : (
            <div className="mud-cartao mud-escolha">
              <p className="mud-texto"><Truck size={16} /> Mudanças {horario}. Escolha o dia (um dia ocupado vale para o seu bloco inteiro).</p>
              <CalendarioMes inicio={amanha} fim={limite} ocupados={ocupados}
                permitido={(iso) => diaPermitido(iso, config, hojeIso)} selecionado={escolhido} onEscolher={setEscolhido} />
              <button type="button" className="adm-btn" disabled={!escolhido} onClick={() => setConfirmar('agendar')}>
                <CalendarCheck size={15} /> {escolhido ? `Agendar para ${new Date(`${escolhido}T12:00:00`).toLocaleDateString('pt-BR')}` : 'Escolha um dia'}
              </button>
            </div>
          )}
        {erro && <div className="adm-erro" role="alert">{erro}</div>}
      </div>

      {confirmar && (
        <Janela
          icone={confirmar === 'agendar' ? CalendarCheck : CalendarX}
          tom={confirmar === 'agendar' ? 'padrao' : 'perigo'}
          titulo={confirmar === 'agendar' ? 'Agendar mudança' : 'Cancelar mudança'}
          subtitulo={dataLonga(confirmar === 'agendar' ? escolhido : minha.data)}
          largura="pequena"
          bloqueada={salvando}
          onFechar={() => setConfirmar(null)}
          rodape={<>
            <button type="button" className="janela-btn janela-btn-sec btn-cancelar" onClick={() => setConfirmar(null)} disabled={salvando}>Voltar</button>
            <button type="button" className={`janela-btn ${confirmar === 'agendar' ? 'janela-btn-pri' : 'janela-btn-perigo'}`} onClick={executar} disabled={salvando}>
              {salvando ? <><Loader2 size={16} className="janela-girando" /> Salvando...</> : confirmar === 'agendar' ? 'Agendar' : 'Cancelar mudança'}
            </button>
          </>}
        >
          <p className="janela-texto">
            {confirmar === 'agendar'
              ? <>A mudança pode ser feita <strong>{horario}</strong>. O síndico é avisado e anuncia no mural que o elevador de serviço do seu bloco estará em uso.</>
              : <>O dia fica livre para outros moradores do bloco.{minha?.aviso_id ? ' O aviso no mural sai automaticamente.' : ''}</>}
          </p>
        </Janela>
      )}
    </Pagina>
  );
}
