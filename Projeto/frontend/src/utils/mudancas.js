// Regras do agendamento de mudança que não dependem de tela nem de banco (o banco confere de novo).

export const DIAS_ANTECEDENCIA_MAX = 60;

// Dias da semana na ordem do banco (0 = domingo … 6 = sábado)
export const DIAS_MUDANCA = [
  { valor: 0, curto: 'Dom', nome: 'domingo' },
  { valor: 1, curto: 'Seg', nome: 'segunda' },
  { valor: 2, curto: 'Ter', nome: 'terça' },
  { valor: 3, curto: 'Qua', nome: 'quarta' },
  { valor: 4, curto: 'Qui', nome: 'quinta' },
  { valor: 5, curto: 'Sex', nome: 'sexta' },
  { valor: 6, curto: 'Sáb', nome: 'sábado' },
];

// '08:00:00' → '8h'; '17:30:00' → '17h30'
const hora = (t) => {
  const [h, m] = String(t || '').split(':');
  return `${Number(h)}h${m && m !== '00' ? m : ''}`;
};
export const textoHorario = (inicio, fim) => `das ${hora(inicio)} às ${hora(fim)}`;

// Datas 'aaaa-mm-dd' comparadas como dias (sem fuso)
const diaUTC = (iso) => new Date(`${iso}T00:00:00Z`);
const diasEntre = (de, ate) => Math.round((diaUTC(ate) - diaUTC(de)) / 864e5);

// O morador pode escolher este dia? (dia da semana configurado, de amanhã até 60 dias)
export const diaPermitido = (iso, config, hojeIso) => {
  if (!config || !iso) return false;
  const distancia = diasEntre(hojeIso, iso);
  if (distancia < 1 || distancia > DIAS_ANTECEDENCIA_MAX) return false;
  return (config.dias_semana || []).includes(diaUTC(iso).getUTCDay());
};
