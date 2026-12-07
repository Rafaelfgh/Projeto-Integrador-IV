-- Correções da revisão: aviso de mudança excluído leva junto as notificações "Novo aviso" (o sino não fica com
-- a data errada); revogar uma mudança de hoje cujo horário já terminou é recusado.

create or replace function private.excluir_aviso_mudanca(p_aviso bigint) returns void
language sql security definer set search_path = '' as $$
  delete from public.notificacoes where referencia_tipo = 'aviso' and referencia_id = p_aviso::text;
  delete from public.avisos where id = p_aviso;
$$;
revoke all on function private.excluir_aviso_mudanca(bigint) from public, anon, authenticated;

create or replace function public.alterar_mudanca(p_id bigint, p_data date) returns void
language plpgsql security definer set search_path = '' as $$
declare
  x record;
  u record;
  d uuid;
begin
  select * into x from public.mudancas where id = p_id for update;
  select * into u from private.minha_unidade();
  if x.id is null or u.apartamento is null
     or x.condominio_id <> u.condominio_id or x.bloco <> u.bloco or x.apartamento <> u.apartamento then
    raise exception 'Só o apartamento que agendou pode alterar.' using errcode = '42501';
  end if;
  if x.status <> 'agendada' or x.data < private.hoje_br() then
    raise exception 'Esta mudança não pode mais ser alterada.' using errcode = '23514';
  end if;
  if p_data = x.data then
    raise exception 'Escolha um dia diferente do atual.' using errcode = '23514', hint = 'data';
  end if;
  perform private.validar_dia_mudanca(x.condominio_id, p_data);

  begin
    update public.mudancas set data = p_data, aviso_id = null where id = p_id;
  exception when unique_violation then
    raise exception 'Este dia já está ocupado no seu bloco. Escolha outro.' using errcode = '23505', hint = 'ocupado';
  end;
  if x.aviso_id is not null then
    perform private.excluir_aviso_mudanca(x.aviso_id);
  end if;

  for d in select * from private.gestores_para_notificar(x.condominio_id) loop
    perform private.notificar(
      d, x.condominio_id, 'MUDANCA_ALTERADA', 'Mudança com novo dia',
      format('%s (Bloco %s, Apt %s) mudou a mudança de %s para %s.%s', u.nome, x.bloco, x.apartamento,
             to_char(x.data, 'DD/MM/YYYY'), to_char(p_data, 'DD/MM/YYYY'),
             case when x.aviso_id is not null then ' O aviso saiu do mural: avalie e avise de novo.' else '' end),
      'mudanca', x.id::text, 'normal', auth.uid(), u.nome);
  end loop;
end $$;

create or replace function public.cancelar_mudanca(p_id bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare
  x record;
  u record;
  d uuid;
begin
  select * into x from public.mudancas where id = p_id for update;
  select * into u from private.minha_unidade();
  if x.id is null or u.apartamento is null
     or x.condominio_id <> u.condominio_id or x.bloco <> u.bloco or x.apartamento <> u.apartamento then
    raise exception 'Só o apartamento que agendou pode cancelar.' using errcode = '42501';
  end if;
  if x.status = 'revogada' then
    update public.mudancas set dispensada_em = coalesce(dispensada_em, now()) where id = p_id;
    return;
  end if;
  if x.status <> 'agendada' or x.data < private.hoje_br() then
    raise exception 'Esta mudança não pode mais ser cancelada.' using errcode = '23514';
  end if;

  update public.mudancas set status = 'cancelada', cancelada_em = now(), aviso_id = null where id = p_id;
  if x.aviso_id is not null then
    perform private.excluir_aviso_mudanca(x.aviso_id);
  end if;

  for d in select * from private.gestores_para_notificar(x.condominio_id) loop
    perform private.notificar(
      d, x.condominio_id, 'MUDANCA_CANCELADA', 'Mudança cancelada',
      format('%s (Bloco %s, Apt %s) cancelou a mudança de %s.%s', u.nome, x.bloco, x.apartamento, to_char(x.data, 'DD/MM/YYYY'),
             case when x.aviso_id is not null then ' O aviso saiu do mural.' else '' end),
      'mudanca', x.id::text, 'normal', auth.uid(), u.nome);
  end loop;
end $$;

create or replace function public.revogar_mudanca(p_id bigint, p_motivo text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  x        record;
  v_motivo text := btrim(coalesce(p_motivo, ''));
  v_nome   text;
  d        uuid;
begin
  select * into x from public.mudancas where id = p_id for update;
  if x.id is null or not private.is_gestor(x.condominio_id) then
    raise exception 'Só o síndico ou o Master revogam mudanças.' using errcode = '42501';
  end if;
  if x.status <> 'agendada' or x.data < private.hoje_br() then
    raise exception 'Esta mudança foi cancelada ou já passou.' using errcode = '23514';
  end if;
  if private.mudanca_encerrada(x.data, coalesce((select c.fim from public.mudanca_config c where c.condominio_id = x.condominio_id), time '23:59:59')) then
    raise exception 'O horário desta mudança já terminou.' using errcode = '23514', hint = 'encerrada';
  end if;
  if char_length(v_motivo) < 3 then
    raise exception 'Escreva a justificativa para o morador.' using errcode = '23514', hint = 'motivo';
  end if;
  if private.contem_palavrao(v_motivo) then
    raise exception 'A justificativa tem palavras não permitidas.' using errcode = '23514', hint = 'palavrao';
  end if;

  update public.mudancas
     set status = 'revogada', motivo_revogacao = v_motivo, revogada_em = now(), revogada_por = auth.uid(), aviso_id = null
   where id = p_id;
  if x.aviso_id is not null then
    perform private.excluir_aviso_mudanca(x.aviso_id);
  end if;

  v_nome := coalesce(private.nome_usuario(auth.uid()), 'Administração');
  for d in
    select m.id from public."Moradores" m
     where m.condominio_id = x.condominio_id and m.status = 'ATIVO'
       and upper(btrim(coalesce(m.bloco, ''))) = x.bloco and upper(btrim(m.apartamento)) = x.apartamento
  loop
    perform private.notificar(
      d, x.condominio_id, 'MUDANCA_REVOGADA', 'Mudança revogada',
      format('A administração revogou a mudança de %s. Motivo: %s', to_char(x.data, 'DD/MM/YYYY'), left(v_motivo, 140)),
      'mudanca', x.id::text, 'normal', auth.uid(), v_nome);
  end loop;
end $$;
