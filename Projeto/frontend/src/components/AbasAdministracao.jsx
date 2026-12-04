import React from 'react';
import { useNavigate } from 'react-router-dom';
import { Shield, Layers, CalendarDays, ShieldCheck, Truck } from 'lucide-react';

const ABAS = [
  ['sindico', '/administracao', Shield, 'Síndico'],
  ['blocos', '/blocos', Layers, 'Blocos'],
  ['dependencias', '/dependencias', CalendarDays, 'Dependências'],
  ['funcionarios', '/funcionarios', ShieldCheck, 'Funcionários'],
  ['mudancas', '/administracao/mudancas', Truck, 'Mudanças'],
];

// Subtelas da aba Administração (Master e síndico), no topo de cada uma
export default function AbasAdministracao({ ativa }) {
  const navigate = useNavigate();
  return (
    <nav className="adm-abas" aria-label="Administração">
      {ABAS.map(([chave, rota, Icone, rotulo]) => (
        <button key={chave} type="button" className={ativa === chave ? 'ativa' : ''} aria-current={ativa === chave ? 'page' : undefined}
          onClick={() => ativa !== chave && navigate(rota)}>
          <Icone size={15} aria-hidden="true" /> {rotulo}
        </button>
      ))}
    </nav>
  );
}
