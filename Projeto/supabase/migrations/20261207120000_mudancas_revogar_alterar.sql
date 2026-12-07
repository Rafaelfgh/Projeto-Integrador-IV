-- Mudança: o morador altera o dia; o síndico revoga com justificativa; o morador revogado reagenda ou cancela.
-- Cancelar, alterar ou revogar uma mudança já anunciada EXCLUI o aviso do mural (ela volta para "não avisado").
-- ADITIVA: colunas novas e um estado novo ('revogada').

alter table public.mudancas
  add column if not exists motivo_revogacao text,
  add column if not exists revogada_em      timestamptz,
  add column if not exists revogada_por     uuid,
  add column if not exists dispensada_em    timestamptz;  -- revogada que o morador já resolveu (reagendou ou cancelou)
alter table public.mudancas drop constraint if exists mudancas_status_check;
alter table public.mudancas add constraint mudancas_status_check check (status in ('agendada', 'cancelada', 'revogada'));

-- Regras do dia (as mesmas para agendar e alterar)
create or replace function private.validar_dia_mudanca(p_cond bigint, p_data date) returns void
language plpgsql stable set search_path = '' as $$
declare
  c record;
begin
  select * into c from public.mudanca_config where condominio_id = p_cond;
  if c.condominio_id is null then
    raise exception 'Agendamento de mudança ainda não liberado pela administração.' using errcode = '23514', hint = 'sem_config';
  end if;
  if p_data is null or p_data <= private.hoje_br() or p_data > private.hoje_br() + 60 then
    raise exception 'Escolha um dia entre amanhã e os próximos 60 dias.' using errcode = '23514', hint = 'data';
  end if;
  if not (extract(dow from p_data)::smallint = any (c.dias_semana)) then
    raise exception 'Não há mudanças neste dia da semana.' using errcode = '23514', hint = 'data';
  end if;
end $$;

create or replace function public.agendar_mudanca(p_data date) returns bigint
language plpgsql security definer set search_path = '' as $$
declare
  u    record;
  v_id bigint;
  d    uuid;
begin
  select * into u from private.minha_unidade();
  if u.apartamento is null then
    raise exception 'Só moradores agendam mudança.' using errcode = '42501';
  end if;
  perform private.validar_dia_mudanca(u.condominio_id, p_data);

  perform pg_advisory_xact_lock(hashtext(format('mudanca:%s:%s:%s', u.condominio_id, u.bloco, u.apartamento)));
  if exists (select 1 from public.mudancas x
              where x.condominio_id = u.condominio_id and x.bloco = u.bloco and x.apartamento = u.apartamento
                and x.status = 'agendada' and x.data >= private.hoje_br()) then
    raise exception 'Seu apartamento já tem uma mudança agendada. Altere ou cancele a atual.' using errcode = '23514', hint = 'ja_agendada';
  end if;

  begin
    insert into public.mudancas (condominio_id, morador_id, bloco, apartamento, data)
    values (u.condominio_id, auth.uid(), u.bloco, u.apartamento, p_data)
    returning id into v_id;
  exception when unique_violation then
    raise exception 'Este dia já está ocupado no seu bloco. Escolha outro.' using errcode = '23505', hint = 'ocupado';
  end;
  -- reagendar depois de uma revogação resolve a revogada
  update public.mudancas set dispensada_em = now()
   where condominio_id = u.condominio_id and bloco = u.bloco and apartamento = u.apartamento
     and status = 'revogada' and dispensada_em is null;

  for d in select * from private.gestores_para_notificar(u.condominio_id) loop
    perform private.notificar(
      d, u.condominio_id, 'MUDANCA_AGENDADA', 'Mudança agendada',
      format('%s (Bloco %s, Apt %s) agendou mudança para %s.', u.nome, u.bloco, u.apartamento, to_char(p_data, 'DD/MM/YYYY')),
      'mudanca', v_id::text, 'normal', auth.uid(), u.nome);
  end loop;
  return v_id;
end $$;

-- Morador troca o dia: o aviso anunciado é excluído e a mudança volta para o síndico avaliar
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
    delete from public.avisos where id = x.aviso_id;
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

-- Cancelar: agendada → cancelada (o aviso é excluído); revogada → resolvida (o morador desistiu)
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
    delete from public.avisos where id = x.aviso_id;
  end if;

  for d in select * from private.gestores_para_notificar(x.condominio_id) loop
    perform private.notificar(
      d, x.condominio_id, 'MUDANCA_CANCELADA', 'Mudança cancelada',
      format('%s (Bloco %s, Apt %s) cancelou a mudança de %s.%s', u.nome, x.bloco, x.apartamento, to_char(x.data, 'DD/MM/YYYY'),
             case when x.aviso_id is not null then ' O aviso saiu do mural.' else '' end),
      'mudanca', x.id::text, 'normal', auth.uid(), u.nome);
  end loop;
end $$;

-- Síndico/Master revoga com justificativa: o dia fica livre, o aviso é excluído e o apartamento é avisado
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
    delete from public.avisos where id = x.aviso_id;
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

revoke all on function public.alterar_mudanca(bigint, date) from public, anon;
revoke all on function public.revogar_mudanca(bigint, text) from public, anon;
grant execute on function public.alterar_mudanca(bigint, date) to authenticated;
grant execute on function public.revogar_mudanca(bigint, text) to authenticated;
