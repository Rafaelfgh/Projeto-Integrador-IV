import React, { useState, useEffect, useCallback } from 'react';
import { UserPlus, Loader2, Users, X, Plus, Ban, ChevronDown, ChevronUp, Inbox } from 'lucide-react';
import Pagina from '../components/Pagina';
import ErroCarregamento from '../components/ErroCarregamento';
import Janela from '../components/Janela';
import { useAuth } from '../contexts/AuthContext';
import { supabase } from '../backend/supabaseClient';
import { mascaraCPF, somenteLetras } from '../utils/mascaras';
import { validarConvidados, textoVencimento, MAX_CONVIDADOS } from '../utils/convidados';

const padrao = (t) => String(t ?? '').trim().toUpperCase();
const LINHA_VAZIA = () => ({ id: crypto.randomUUID(), nome: '', cpf: '' });
const quando = (d) => new Date(d).toLocaleString('pt-BR', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' });

// Janela para montar a lista (nova liberação ou adicionar a uma que ainda vale)
function JanelaLista({ titulo, jaTem = 0, onSalvar, onFechar }) {
  const [linhas, setLinhas] = useState([LINHA_VAZIA()]);
  const [salvando, setSalvando] = useState(false);
  const [erro, setErro] = useState(null);
  const mudar = (id, campo, valor) => setLinhas(ls => ls.map(l => (l.id === id ? { ...l, [campo]: valor } : l)));

  const salvar = async (e) => {
    e.preventDefault();
    const problema = validarConvidados(linhas, jaTem);
    if (problema) return setErro(problema);
    setSalvando(true);
    setErro(null);
    const falha = await onSalvar(linhas.filter(l => l.nome.trim() || l.cpf.trim()).map(l => ({ nome: l.nome.trim(), cpf: l.cpf })));
    setSalvando(false);
    if (falha) setErro(falha);
  };

  return (
    <Janela as="form" onSubmit={salvar} icone={UserPlus} titulo={titulo}
      subtitulo="Vale por 24 horas. A portaria confere o nome e o CPF na entrada." largura="media"
      bloqueada={salvando} onFechar={onFechar}
      rodape={<>
        <button type="button" className="janela-btn janela-btn-sec btn-cancelar" onClick={onFechar} disabled={salvando}>Cancelar</button>
        <button type="submit" className="janela-btn janela-btn-pri" disabled={salvando}>
          {salvando ? <><Loader2 size={16} className="janela-girando" /> Salvando...</> : <><UserPlus size={16} /> Liberar</>}
        </button>
      </>}>
      <div className="conv-linhas">
        {linhas.map((l, i) => (
          <div key={l.id} className="conv-linha">
            <input className="janela-input" placeholder={`Nome do convidado ${i + 1}`} aria-label={`Nome do convidado ${i + 1}`}
              maxLength={120} value={l.nome} onChange={(e) => mudar(l.id, 'nome', somenteLetras(e.target.value))} />
            <input className="janela-input conv-cpf" placeholder="CPF" aria-label={`CPF do convidado ${i + 1}`} inputMode="numeric"
              maxLength={14} value={l.cpf} onChange={(e) => mudar(l.id, 'cpf', mascaraCPF(e.target.value))} />
            {linhas.length > 1 && (
              <button type="button" className="enq-remover" aria-label={`Remover convidado ${i + 1}`}
                onClick={() => setLinhas(ls => ls.filter(x => x.id !== l.id))}><X size={14} /></button>
            )}
          </div>
        ))}
        {linhas.length + jaTem < MAX_CONVIDADOS && (
          <button type="button" className="av-link" onClick={() => setLinhas(ls => [...ls, LINHA_VAZIA()])}><Plus size={14} /> Adicionar outro convidado</button>
        )}
      </div>
      {erro && <p className="janela-erro" role="alert">{erro}</p>}
    </Janela>
  );
}

// Morador: libera listas de convidados por 24 h
export default function ConvidadosMorador() {
  const { currentUser } = useAuth();
  const cond = currentUser?.condominio_id;
  const bloco = padrao(currentUser?.bloco);
  const apto = padrao(currentUser?.apartamento);
  const [lista, setLista] = useState(null);
  const [erroCarga, setErroCarga] = useState(false);
  const [janela, setJanela] = useState(null);     // { tipo: 'nova' | 'adicionar' | 'cancelar', lib? }
  const [aberta, setAberta] = useState(null);     // id da liberação com a lista aberta
  const [salvando, setSalvando] = useState(false);
  const [erroCancelar, setErroCancelar] = useState(null);
  const [agora, setAgora] = useState(() => new Date());

  const carregar = useCallback(async () => {
    if (!cond) return;
    setErroCarga(false);
    const { data, error } = await supabase.from('liberacoes')
      .select('id, criada_em, expira_em, cancelada_em, liberacao_convidados(id, nome)')
      .eq('condominio_id', cond).eq('bloco', bloco).eq('apartamento', apto)
      .order('criada_em', { ascending: false }).limit(20);
    if (error) { console.error('Erro ao carregar liberações:', error); setErroCarga(true); return; }
    setAgora(new Date());
    setLista(data || []);
  }, [cond, bloco, apto]);

  useEffect(() => { carregar(); }, [carregar]);

  const valendo = (l) => !l.cancelada_em && new Date(l.expira_em) > agora;
  const ativas = (lista || []).filter(valendo);
  const anteriores = (lista || []).filter(l => !valendo(l)).slice(0, 5);

  const salvarLista = async (convidados) => {
    const { error } = janela.tipo === 'nova'
      ? await supabase.rpc('criar_liberacao', { p_convidados: convidados })
      : await supabase.rpc('adicionar_convidados', { p_liberacao: janela.lib.id, p_convidados: convidados });
    if (error) return error.message;
    setJanela(null);
    carregar();
    return null;
  };

  const cancelar = async () => {
    setSalvando(true);
    setErroCancelar(null);
    const { error } = await supabase.rpc('cancelar_liberacao', { p_id: janela.lib.id });
    setSalvando(false);
    if (error) { setErroCancelar('Não foi possível cancelar. Confira a internet e tente de novo.'); return; }
    setJanela(null);
    carregar();
  };

  const cartao = (l, ativa) => (
    <article key={l.id} className={`conv-card${ativa ? '' : ' conv-card-antiga'}`}>
      <div className="conv-card-topo">
        <span className="rv-dep-icone"><Users size={18} /></span>
        <div className="conv-card-textos">
          <h3>Liberação de {quando(l.criada_em)}</h3>
          <p>{l.liberacao_convidados.length} {l.liberacao_convidados.length === 1 ? 'convidado' : 'convidados'} · {l.cancelada_em ? 'cancelada' : textoVencimento(l.expira_em, agora)}</p>
        </div>
        <button type="button" className="conv-expandir" aria-expanded={aberta === l.id} onClick={() => setAberta(aberta === l.id ? null : l.id)}>
          {aberta === l.id ? <ChevronUp size={16} /> : <ChevronDown size={16} />} Lista
        </button>
      </div>
      {aberta === l.id && (
        <ul className="conv-nomes">{l.liberacao_convidados.map(c => <li key={c.id}>{c.nome}</li>)}</ul>
      )}
      {ativa && (
        <div className="mud-acoes">
          <button type="button" className="adm-btn" onClick={() => setJanela({ tipo: 'adicionar', lib: l })}><Plus size={15} /> Adicionar convidados</button>
          <button type="button" className="adm-btn adm-btn-perigo" onClick={() => { setErroCancelar(null); setJanela({ tipo: 'cancelar', lib: l }); }}><Ban size={15} /> Cancelar</button>
        </div>
      )}
    </article>
  );

  return (
    <Pagina titulo="Convidados" subtitulo="Libere a entrada dos seus convidados por 24 horas">
      <div className="mud-container">
        <div>
          <button type="button" className="btn-hab conv-nova" onClick={() => setJanela({ tipo: 'nova' })}><UserPlus size={16} /> Nova liberação</button>
        </div>
        {erroCarga ? <ErroCarregamento onTentar={carregar} />
          : lista === null ? <p className="mud-texto"><Loader2 size={16} className="janela-girando" /> Carregando…</p>
          : (
            <>
              {ativas.length === 0
                ? <div className="mud-vazio"><Inbox size={28} /><p>Nenhuma liberação valendo agora.</p></div>
                : <div className="conv-grade">{ativas.map(l => cartao(l, true))}</div>}
              {anteriores.length > 0 && (
                <section>
                  <h3 className="conv-secao">Anteriores</h3>
                  <div className="conv-grade">{anteriores.map(l => cartao(l, false))}</div>
                </section>
              )}
            </>
          )}
      </div>

      {(janela?.tipo === 'nova' || janela?.tipo === 'adicionar') && (
        <JanelaLista titulo={janela.tipo === 'nova' ? 'Nova liberação' : 'Adicionar convidados'}
          jaTem={janela.tipo === 'adicionar' ? janela.lib.liberacao_convidados.length : 0}
          onSalvar={salvarLista} onFechar={() => setJanela(null)} />
      )}
      {janela?.tipo === 'cancelar' && (
        <Janela icone={Ban} tom="perigo" titulo="Cancelar liberação" subtitulo={`Liberação de ${quando(janela.lib.criada_em)}`}
          largura="pequena" bloqueada={salvando} onFechar={() => setJanela(null)}
          rodape={<>
            <button type="button" className="janela-btn janela-btn-sec btn-cancelar" onClick={() => setJanela(null)} disabled={salvando}>Voltar</button>
            <button type="button" className="janela-btn janela-btn-perigo" onClick={cancelar} disabled={salvando}>
              {salvando ? <><Loader2 size={16} className="janela-girando" /> Cancelando...</> : 'Cancelar liberação'}
            </button>
          </>}>
          <p className="janela-texto">A portaria deixa de ver esta lista na hora.</p>
          {erroCancelar && <p className="janela-erro" role="alert">{erroCancelar}</p>}
        </Janela>
      )}
    </Pagina>
  );
}
