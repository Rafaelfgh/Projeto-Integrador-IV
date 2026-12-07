import React, { useState, useEffect, useCallback } from 'react';
import { Users, Loader2, Inbox, ShieldCheck, RefreshCw } from 'lucide-react';
import Pagina from '../components/Pagina';
import ErroCarregamento from '../components/ErroCarregamento';
import Janela from '../components/Janela';
import SeletorUnidade from '../components/SeletorUnidade';
import { useAuth } from '../contexts/AuthContext';
import { supabase } from '../backend/supabaseClient';
import { mascaraCPF } from '../utils/mascaras';
import { VAZIO_UNIDADE, partesDoApartamento, rotuloBloco } from '../utils/unidades';
import { textoVencimento } from '../utils/convidados';

// Portaria (porteiro, síndico/gestor, Master): liberações válidas agora, por apartamento
export default function ConvidadosPortaria() {
  const { currentUser } = useAuth();
  const cond = currentUser?.condominio_id;
  const semAcesso = currentUser?.role === 'FUNCIONARIO' && !currentUser?.porteiro;
  const [lista, setLista] = useState(null);
  const [blocos, setBlocos] = useState([]);
  const [filtro, setFiltro] = useState(VAZIO_UNIDADE);
  const [erroCarga, setErroCarga] = useState(false);
  const [aberta, setAberta] = useState(null);
  const [agora, setAgora] = useState(() => new Date());

  const carregar = useCallback(async () => {
    if (!cond || semAcesso) return;
    setErroCarga(false);
    const [libs, bl] = await Promise.all([
      supabase.from('liberacoes').select('id, bloco, apartamento, criada_em, expira_em, liberacao_convidados(id, nome, cpf)')
        .eq('condominio_id', cond).is('cancelada_em', null).gt('expira_em', new Date().toISOString())
        .order('expira_em', { ascending: true }),
      supabase.rpc('blocos_do_condominio', { p_condominio_id: cond }),
    ]);
    if (libs.error) { console.error('Erro ao carregar liberações:', libs.error); setErroCarga(true); return; }
    setAgora(new Date());
    setLista(libs.data || []);
    setBlocos(bl.data || []);
  }, [cond, semAcesso]);

  useEffect(() => { carregar(); }, [carregar]);

  // Tela aberta o dia todo na portaria: relógio a cada 30 s (some o que venceu) e nova busca a cada
  // 1 min e quando a janela volta ao foco (some o que o morador cancelou)
  useEffect(() => {
    const relogio = setInterval(() => setAgora(new Date()), 30000);
    const busca = setInterval(carregar, 60000);
    window.addEventListener('focus', carregar);
    return () => { clearInterval(relogio); clearInterval(busca); window.removeEventListener('focus', carregar); };
  }, [carregar]);

  // "Ver lista" busca de novo: se foi cancelada ou venceu, o banco já não devolve
  const abrirLista = async (l) => {
    const { data } = await supabase.from('liberacoes').select('id, bloco, apartamento, criada_em, expira_em, liberacao_convidados(id, nome, cpf)')
      .eq('id', l.id).is('cancelada_em', null).gt('expira_em', new Date().toISOString()).maybeSingle();
    if (!data) { carregar(); return; }
    setAberta(data);
  };

  const passaFiltro = (l) => {
    if (!filtro.bloco) return true;
    if (l.bloco.toLowerCase() !== filtro.bloco.trim().toLowerCase()) return false;
    const partes = partesDoApartamento(l.apartamento);
    if (filtro.andar && partes?.andar !== filtro.andar) return false;
    if (filtro.apto && partes?.apto !== filtro.apto) return false;
    return true;
  };
  const visiveis = (lista || []).filter(l => new Date(l.expira_em) > agora).filter(passaFiltro);

  if (semAcesso) {
    return (
      <Pagina titulo="Convidados liberados">
        <div className="mud-vazio"><ShieldCheck size={36} /><p>Só a portaria acessa os convidados liberados.</p></div>
      </Pagina>
    );
  }

  return (
    <Pagina titulo="Convidados liberados" subtitulo="Liberações valendo agora, por apartamento">
      <div className="mud-container conv-portaria">
        {blocos.length > 0 && (
          <div className="pm-filtro">
            <span className="pm-filtro-titulo">Filtrar por apartamento</span>
            <div className="pm-filtro-campos">
              <SeletorUnidade blocos={blocos} valor={filtro} onChange={setFiltro} idBase="filtro-conv" obrigatorio={false}
                classes={{ grupo: 'pm-filtro-grupo', rotulo: 'pm-filtro-rotulo', select: 'pm-filtro-select' }}
                vazios={{ bloco: 'Todos os blocos', andar: 'Todos os andares', apto: 'Todos' }} />
            </div>
            {filtro.bloco && <button type="button" className="pm-filtro-limpar" onClick={() => setFiltro(VAZIO_UNIDADE)}>Limpar filtro</button>}
          </div>
        )}
        <div><button type="button" className="conv-atualizar" onClick={carregar}><RefreshCw size={14} /> Atualizar</button></div>

        {erroCarga ? <ErroCarregamento onTentar={carregar} />
          : lista === null ? <p className="mud-texto"><Loader2 size={16} className="janela-girando" /> Carregando…</p>
          : visiveis.length === 0 ? <div className="mud-vazio"><Inbox size={28} /><p>{lista.length ? 'Nenhuma liberação para este apartamento.' : 'Nenhuma liberação valendo agora.'}</p></div>
          : (
            <div className="conv-grade">
              {visiveis.map(l => (
                <article key={l.id} className="conv-card">
                  <div className="conv-card-topo">
                    <span className="rv-dep-icone"><Users size={18} /></span>
                    <div className="conv-card-textos">
                      <h3>Liberação · {rotuloBloco(l.bloco)} · Apto {l.apartamento}</h3>
                      <p>{l.liberacao_convidados.length} {l.liberacao_convidados.length === 1 ? 'convidado' : 'convidados'} · {textoVencimento(l.expira_em, agora)}</p>
                    </div>
                  </div>
                  <button type="button" className="btn-hab rv-dep-btn" onClick={() => abrirLista(l)}><Users size={15} /> Ver lista</button>
                </article>
              ))}
            </div>
          )}
      </div>

      {aberta && (
        <Janela icone={Users} titulo={`Liberação · ${rotuloBloco(aberta.bloco)} · Apto ${aberta.apartamento}`}
          subtitulo={`Confira o nome e o CPF no documento · ${textoVencimento(aberta.expira_em, agora)}`}
          largura="media" onFechar={() => setAberta(null)}
          rodape={<button type="button" className="janela-btn janela-btn-sec" onClick={() => setAberta(null)}>Fechar</button>}>
          <ul className="conv-lista-portaria">
            {aberta.liberacao_convidados.map(c => (
              <li key={c.id}><strong>{c.nome}</strong><span>CPF {c.cpf ? mascaraCPF(c.cpf) : '—'}</span></li>
            ))}
          </ul>
        </Janela>
      )}
    </Pagina>
  );
}
