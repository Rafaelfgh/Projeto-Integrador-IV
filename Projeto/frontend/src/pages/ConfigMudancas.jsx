import React, { useState, useEffect, useCallback } from 'react';
import { Truck, Loader2, Check } from 'lucide-react';
import Pagina from '../components/Pagina';
import AbasAdministracao from '../components/AbasAdministracao';
import ErroCarregamento from '../components/ErroCarregamento';
import { useAuth } from '../contexts/AuthContext';
import { supabase } from '../backend/supabaseClient';
import { DIAS_MUDANCA, textoHorario } from '../utils/mudancas';

const PADRAO = { dias_semana: [1, 2, 3, 4, 5, 6], inicio: '08:00', fim: '17:00' };

// Administração → Mudanças: dias da semana e horário em que os moradores podem fazer mudança
export default function ConfigMudancas() {
  const { currentUser } = useAuth();
  const cond = currentUser?.condominio_id;
  const [form, setForm] = useState(null);
  const [existe, setExiste] = useState(false);
  const [erroCarga, setErroCarga] = useState(false);
  const [salvando, setSalvando] = useState(false);
  const [mensagem, setMensagem] = useState(null); // { tipo: 'ok' | 'erro', texto }

  const carregar = useCallback(async () => {
    if (!cond) return;
    setErroCarga(false);
    const { data, error } = await supabase.from('mudanca_config').select('dias_semana, inicio, fim').eq('condominio_id', cond).maybeSingle();
    if (error) { setErroCarga(true); return; }
    setExiste(!!data);
    setForm(data ? { ...data, inicio: data.inicio.slice(0, 5), fim: data.fim.slice(0, 5) } : PADRAO);
  }, [cond]);

  useEffect(() => { carregar(); }, [carregar]);

  const alternarDia = (v) => setForm(f => ({
    ...f, dias_semana: f.dias_semana.includes(v) ? f.dias_semana.filter(d => d !== v) : [...f.dias_semana, v].sort(),
  }));

  const salvar = async (e) => {
    e.preventDefault();
    setMensagem(null);
    if (form.dias_semana.length === 0) return setMensagem({ tipo: 'erro', texto: 'Escolha pelo menos um dia da semana.' });
    if (form.fim <= form.inicio) return setMensagem({ tipo: 'erro', texto: 'O horário final precisa ser depois do inicial.' });
    setSalvando(true);
    const { error } = await supabase.from('mudanca_config')
      .upsert({ condominio_id: cond, dias_semana: form.dias_semana, inicio: form.inicio, fim: form.fim }, { onConflict: 'condominio_id' });
    setSalvando(false);
    if (error) return setMensagem({ tipo: 'erro', texto: error.message });
    setExiste(true);
    setMensagem({ tipo: 'ok', texto: 'Salvo. Os moradores já podem agendar nesses dias.' });
  };

  return (
    <Pagina titulo="Administração" subtitulo="Síndico, blocos, dependências, funcionários e mudanças">
      <AbasAdministracao ativa="mudancas" />
      <div className="adm-container">
        {erroCarga ? <ErroCarregamento onTentar={carregar} /> : !form ? (
          <p className="adm-texto"><Loader2 size={16} className="janela-girando" /> Carregando…</p>
        ) : (
          <form className="adm-cartao" onSubmit={salvar}>
            <h3 className="adm-titulo"><Truck size={17} /> Mudanças</h3>
            <p className="adm-texto">
              {existe ? 'Os moradores agendam o dia; o horário é este.' : 'Ainda não configurado: os moradores não conseguem agendar.'}
            </p>
            <span className="adm-rotulo">Dias da semana permitidos</span>
            <div className="mud-dias">
              {DIAS_MUDANCA.map(d => (
                <button key={d.valor} type="button" className={form.dias_semana.includes(d.valor) ? 'ativo' : ''}
                  aria-pressed={form.dias_semana.includes(d.valor)} onClick={() => alternarDia(d.valor)}>{d.curto}</button>
              ))}
            </div>
            <div className="mud-horas">
              <label className="adm-campo"><span className="adm-rotulo">Das</span>
                <input type="time" className="adm-select" value={form.inicio} onChange={(e) => setForm(f => ({ ...f, inicio: e.target.value }))} required /></label>
              <label className="adm-campo"><span className="adm-rotulo">Às</span>
                <input type="time" className="adm-select" value={form.fim} onChange={(e) => setForm(f => ({ ...f, fim: e.target.value }))} required /></label>
            </div>
            {form.fim > form.inicio && <p className="adm-nota">Os moradores vão ver: "Mudanças {textoHorario(form.inicio, form.fim)}".</p>}
            {mensagem && <div className={mensagem.tipo === 'erro' ? 'adm-erro' : 'mud-ok'} role="status">{mensagem.texto}</div>}
            <button type="submit" className="adm-btn" disabled={salvando}>
              {salvando ? <Loader2 size={15} className="janela-girando" /> : <Check size={15} />} Salvar
            </button>
          </form>
        )}
      </div>
    </Pagina>
  );
}
