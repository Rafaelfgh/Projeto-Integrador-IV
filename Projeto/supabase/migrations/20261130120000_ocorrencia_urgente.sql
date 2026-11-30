-- Ocorrência urgente: depois de criada, o síndico/master e os funcionários do condomínio
-- marcam ou desmarcam. Só pela função marcar_urgente (as colunas não mudam por update direto).
-- Quando um funcionário marca, os gestores recebem aviso urgente. Aditiva: o site atual não usa.

alter table public."Ocorrencias"
  add column if not exists urgente boolean not null default false,
  add column if not exists urgente_em timestamptz,
  add column if not exists urgente_por uuid,
  add column if not exists urgente_por_nome text;

-- Guarda: fora da função, quem está logado não mexe nessas colunas
create or replace function private.tg_guardar_urgente()
returns trigger language plpgsql set search_path = '' as $$
begin
  if auth.uid() is not null and coalesce(current_setting('app.urgente', true), '') <> '1' then
    if tg_op = 'INSERT' then
      new.urgente := false; new.urgente_em := null; new.urgente_por := null; new.urgente_por_nome := null;
    else
      new.urgente := old.urgente; new.urgente_em := old.urgente_em;
      new.urgente_por := old.urgente_por; new.urgente_por_nome := old.urgente_por_nome;
    end if;
  end if;
  return new;
end $$;

drop trigger if exists trg_guardar_urgente on public."Ocorrencias";
create trigger trg_guardar_urgente before insert or update on public."Ocorrencias"
for each row execute function private.tg_guardar_urgente();

create or replace function public.marcar_urgente(p_ocorrencia_id bigint, p_urgente boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_cond   bigint;
  v_status text;
  v_titulo text;
  v_gestor boolean;
  v_func   boolean;
  v_nome   text := private.nome_usuario(auth.uid());
begin
  select condominio_id, status, titulo into v_cond, v_status, v_titulo
    from public."Ocorrencias" where id = p_ocorrencia_id for update;
  if v_cond is null then raise exception 'Ocorrência não encontrada.'; end if;

  v_gestor := private.is_gestor(v_cond);
  v_func   := private.is_funcionario(v_cond);
  if not (v_gestor or v_func) then
    raise exception 'Só o síndico e os funcionários marcam uma ocorrência como urgente.' using errcode = '42501';
  end if;
  if v_status = 'Resolvida' then raise exception 'Ocorrência já concluída.'; end if;

  perform set_config('app.urgente', '1', true);
  update public."Ocorrencias"
     set urgente = coalesce(p_urgente, false),
         urgente_em = case when p_urgente then now() end,
         urgente_por = case when p_urgente then auth.uid() end,
         urgente_por_nome = case when p_urgente then v_nome end
   where id = p_ocorrencia_id;
  perform set_config('app.urgente', '', true);

  -- Funcionário marcou: avisa quem gere o condomínio
  if p_urgente and v_func and not v_gestor then
    insert into public.notificacoes (destinatario_id, condominio_id, tipo, titulo, descricao,
                                     referencia_tipo, referencia_id, remetente_id, remetente_nome, prioridade)
    select g, v_cond, 'OCORRENCIA_URGENTE', 'Ocorrência marcada como urgente',
           coalesce(v_nome, 'Um funcionário') || ' marcou como urgente: ' || v_titulo,
           'ocorrencia', p_ocorrencia_id::text, auth.uid(), v_nome, 'urgente'
      from private.gestores_para_notificar(v_cond) g;
  end if;
end $$;

revoke all on function public.marcar_urgente(bigint, boolean) from public, anon;
grant execute on function public.marcar_urgente(bigint, boolean) to authenticated;
