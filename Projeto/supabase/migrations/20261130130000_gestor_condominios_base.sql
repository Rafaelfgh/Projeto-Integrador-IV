-- Gestor de condomínios (síndico profissional): conta própria que pode ser síndico de vários
-- condomínios sem ser morador. ADITIVA: o site no ar continua gravando e lendo morador_id.

-- 1. Perfil profissional -------------------------------------------------------------------
create table if not exists public.sindicos_profissionais (
  id        uuid primary key references auth.users(id) on delete cascade,
  nome      text not null check (char_length(btrim(nome)) between 2 and 120),
  usuario   text not null unique check (usuario ~ '^[a-z0-9._]{3,30}$'),
  telefone  text,
  email     text,
  foto      text,
  criado_em timestamptz not null default now()
);
alter table public.sindicos_profissionais enable row level security;
grant select, update on public.sindicos_profissionais to authenticated;

-- 2. Síndico "de qualquer tipo" --------------------------------------------------------------
alter table public."Gestao_Sindicos"
  add column if not exists sindico_id uuid references auth.users(id) on delete cascade,
  add column if not exists tipo text not null default 'morador' check (tipo in ('morador', 'profissional'));
alter table public."Gestao_Sindicos" alter column morador_id drop not null;
update public."Gestao_Sindicos" set sindico_id = morador_id where sindico_id is null;

-- O site atual grava só morador_id: preenche sindico_id; gestor não tem morador_id
create or replace function private.tg_sindico_preencher()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.sindico_id is null then new.sindico_id := new.morador_id; end if;
  if new.tipo = 'profissional' then
    new.morador_id := null;
    if not exists (select 1 from public.sindicos_profissionais p where p.id = new.sindico_id) then
      raise exception 'Gestor de condomínios não encontrado.';
    end if;
  elsif new.morador_id is null then
    raise exception 'Informe o morador que será síndico.';
  end if;
  return new;
end $$;
drop trigger if exists trg_sindico_preencher on public."Gestao_Sindicos";
create trigger trg_sindico_preencher before insert or update on public."Gestao_Sindicos"
for each row execute function private.tg_sindico_preencher();
alter table public."Gestao_Sindicos" alter column sindico_id set not null;

drop policy if exists gestao_sindicos_select on public."Gestao_Sindicos";
create policy gestao_sindicos_select on public."Gestao_Sindicos" for select to authenticated
  using (sindico_id = (select auth.uid()) or private.is_membro(condominio_id));

-- 3. Quem é síndico / membro / gestor ----------------------------------------------------------
create or replace function private.is_sindico(cond bigint) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public."Gestao_Sindicos" g
     where g.sindico_id = auth.uid() and g.condominio_id = cond and g.ativo
       and (g.tipo = 'profissional'
            or exists (select 1 from public."Moradores" m where m.id = g.sindico_id and m.status = 'ATIVO'))
  );
$$;

create or replace function private.is_membro(cond bigint) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.is_master(cond) or private.is_morador(cond) or private.is_funcionario(cond) or private.is_sindico(cond);
$$;

create or replace function private.papel_usuario(uid uuid, cond bigint) returns text
language sql stable security definer set search_path = '' as $$
  select case
    when uid is null then 'SISTEMA'
    when exists (select 1 from public."Condominios" c where c.id = cond and c.master_id = uid) then 'MASTER'
    when exists (select 1 from public."Gestao_Sindicos" g where g.sindico_id = uid and g.condominio_id = cond and g.ativo) then 'SINDICO'
    when exists (select 1 from public."Funcionarios" f where f.id = uid) then 'FUNCIONARIO'
    else 'MORADOR'
  end;
$$;

create or replace function private.gestores_para_notificar(cond bigint) returns setof uuid
language sql stable security definer set search_path = '' as $$
  select g.sindico_id from public."Gestao_Sindicos" g where g.condominio_id = cond and g.ativo
  union all
  select c.master_id from public."Condominios" c
  where c.id = cond
    and not exists (select 1 from public."Gestao_Sindicos" g where g.condominio_id = cond and g.ativo);
$$;

create or replace function private.nome_usuario(uid uuid) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select nome::text from public."Moradores" where id = uid),
    (select nome::text from public."Funcionarios" where id = uid),
    (select nome::text from public."Masters" where id = uid),
    (select nome from public.sindicos_profissionais where id = uid)
  );
$$;

-- Perfil profissional: o dono vê/edita o seu; Master e síndico veem o gestor dos seus condomínios
create policy sindicos_profissionais_select on public.sindicos_profissionais for select to authenticated
  using (id = (select auth.uid())
         or exists (select 1 from public."Gestao_Sindicos" g
                     where g.sindico_id = sindicos_profissionais.id and g.ativo and private.is_gestor(g.condominio_id))
         or private.is_dev());
create policy sindicos_profissionais_update on public.sindicos_profissionais for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

-- 4. Avisos e recados que falavam com o "morador síndico" ---------------------------------------
create or replace function private.tg_recado_resposta_criada() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  rec    record;
  v_dest uuid;
begin
  select r.id, r.titulo, r.autor_id, r.condominio_id into rec from public.recados r where r.id = new.recado_id;
  for v_dest in
    select distinct x from (
      select rec.autor_id as x
      union all
      select g.sindico_id from public."Gestao_Sindicos" g where g.condominio_id = rec.condominio_id and g.ativo
      union all
      select c.master_id from public."Condominios" c where c.id = rec.condominio_id
      union all
      select private.destinatarios_recado(rec.id)
    ) envolvidos
    where x is not null and x is distinct from new.autor_id
  loop
    perform private.notificar(
      v_dest, new.condominio_id, 'RESPOSTA_RECADO', format('%s respondeu ao recado', new.autor_nome),
      format('"%s": %s', rec.titulo, left(new.texto, 120)), 'recado', rec.id::text, 'normal',
      new.autor_id, new.autor_nome);
  end loop;
  return null;
end $$;

create or replace function private.tg_reclamacao_criada() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  destino uuid;
  nome    text := coalesce(private.nome_usuario(new.morador_id), 'Morador');
begin
  for destino in
    select g.sindico_id from public."Gestao_Sindicos" g where g.condominio_id = new.condominio_id and g.ativo
  loop
    if destino is distinct from new.morador_id then
      perform private.notificar(
        destino, new.condominio_id, 'NOVA_RECLAMACAO', 'Nova reclamação',
        format('%s registrou uma reclamação sobre o Bloco %s, Apt %s.', nome, new.bloco_denunciado, new.apartamento_denunciado),
        'reclamacao', new.id::text, 'normal', new.morador_id, nome);
    end if;
  end loop;
  return null;
end $$;

create or replace function private.tg_gestao_sindico() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  ator text := coalesce(private.nome_usuario(auth.uid()), 'Administração');
begin
  if new.ativo and (tg_op = 'INSERT' or not old.ativo) then
    perform private.notificar(new.sindico_id, new.condominio_id, 'SINDICO_PROMOVIDO', 'Você agora é o síndico',
      'Você foi nomeado síndico do condomínio. Entre de novo para acessar o painel do síndico.',
      'sindico', new.id::text, 'normal', auth.uid(), ator);
  elsif tg_op = 'UPDATE' and old.ativo and not new.ativo then
    perform private.notificar(new.sindico_id, new.condominio_id, 'SINDICO_REMOVIDO', 'Mandato de síndico encerrado',
      case when new.tipo = 'profissional' then 'Você deixou de ser o síndico deste condomínio.'
           else 'Seu perfil voltou a ser de morador.' end,
      'sindico', new.id::text, 'normal', auth.uid(), ator);
  end if;
  return null;
end $$;

create or replace function private.tg_encerrar_recados_ex_sindico() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if old.ativo and (tg_op = 'DELETE' or not new.ativo) then
    update public.recados r
       set encerrado_em = now(),
           encerrado_motivo = format('%s deixou de ser síndico', r.autor_nome)
     where r.condominio_id = old.condominio_id
       and r.autor_id = old.sindico_id
       and r.encerrado_em is null;
  end if;
  return null;
end $$;

-- enviar_recado ganha o condomínio (o gestor tem vários); sem ele, mantém o comportamento antigo
drop function if exists public.enviar_recado(text, text, boolean, uuid[]);
create or replace function public.enviar_recado(p_titulo text, p_texto text, p_para_todos boolean,
                                                p_funcionarios uuid[] default '{}'::uuid[], p_condominio bigint default null)
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  v_cond    bigint;
  v_nome    text;
  v_id      bigint;
  v_validos uuid[];
  v_dest    uuid;
begin
  v_cond := coalesce(p_condominio,
    (select c.id from public."Condominios" c where c.master_id = auth.uid() and c.status = 'ATIVO' limit 1),
    (select g.condominio_id from public."Gestao_Sindicos" g where g.sindico_id = auth.uid() and g.ativo limit 1));
  if v_cond is null or not private.is_gestor(v_cond) then
    raise exception 'Só o síndico ou o master podem enviar recados.' using errcode = '42501';
  end if;

  if not coalesce(p_para_todos, false) then
    select array_agg(f.id) into v_validos
      from public."Funcionarios" f
     where f.id = any(coalesce(p_funcionarios, '{}')) and f.condominio_id = v_cond and f.status = 'ATIVO';
    if coalesce(cardinality(v_validos), 0) = 0 then
      raise exception 'Escolha pelo menos um funcionário.' using errcode = 'P0001', hint = 'destinatarios';
    end if;
  end if;

  v_nome := coalesce(private.nome_usuario(auth.uid()), 'Síndico');
  insert into public.recados (condominio_id, autor_id, autor_nome, titulo, texto, para_todos)
  values (v_cond, auth.uid(), v_nome, btrim(p_titulo), btrim(p_texto), coalesce(p_para_todos, false))
  returning id into v_id;

  if not coalesce(p_para_todos, false) then
    insert into public.recado_destinatarios (recado_id, funcionario_id)
    select v_id, unnest(v_validos);
  end if;

  for v_dest in select private.destinatarios_recado(v_id) loop
    perform private.notificar(
      v_dest, v_cond, 'NOVO_RECADO', format('Novo recado: %s', btrim(p_titulo)),
      left(btrim(p_texto), 140), 'recado', v_id::text, 'normal', auth.uid(), v_nome);
  end loop;

  return v_id;
end $$;
revoke all on function public.enviar_recado(text, text, boolean, uuid[], bigint) from public, anon;
grant execute on function public.enviar_recado(text, text, boolean, uuid[], bigint) to authenticated;

-- 5. Cadastro do gestor --------------------------------------------------------------------------
create or replace function private.tg_novo_usuario() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  meta    jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_cond  bigint;
begin
  if meta ->> 'tipo' = 'morador' then
    perform private.criar_morador(new.id, meta);

  elsif meta ->> 'tipo' = 'sindico_profissional' then
    insert into public.sindicos_profissionais (id, nome, usuario, telefone, email)
    values (
      new.id,
      btrim(meta ->> 'nome'),
      lower(regexp_replace(coalesce(meta ->> 'usuario', ''), '[@\s]', '', 'g')),
      nullif(btrim(meta ->> 'telefone'), ''),
      new.email
    );

  elsif meta ->> 'tipo' = 'master' then
    if jsonb_typeof(meta -> 'blocos') is distinct from 'array' or jsonb_array_length(meta -> 'blocos') = 0 then
      raise exception 'Cadastre pelo menos um bloco.' using errcode = '23514';
    end if;

    insert into public."Masters" (id, nome, telefone, cpf_ou_cnpj)
    values (
      new.id,
      nullif(btrim(meta ->> 'nome'), ''),
      nullif(btrim(meta ->> 'telefone'), ''),
      nullif(btrim(meta ->> 'documento'), '')
    );

    insert into public."Condominios" (nome, endereco, cidade, estado, master_id, status)
    values (
      nullif(btrim(meta ->> 'condominio_nome'), ''),
      nullif(btrim(meta ->> 'endereco'), ''),
      nullif(btrim(meta ->> 'cidade'), ''),
      nullif(btrim(meta ->> 'estado'), ''),
      new.id,
      'PENDENTE'
    )
    returning id into v_cond;

    insert into public.blocos (condominio_id, nome, andares, aptos_por_andar)
    select v_cond, b ->> 'nome', (b ->> 'andares')::int, (b ->> 'aptos_por_andar')::int
      from jsonb_array_elements(meta -> 'blocos') b;

    if jsonb_typeof(meta -> 'dependencias') = 'array' then
      insert into public.dependencias (condominio_id, nome, tipo, dias_semana, horarios)
      select v_cond, d ->> 'nome', d ->> 'tipo',
             array(select (x)::smallint from jsonb_array_elements_text(d -> 'dias_semana') x),
             coalesce(d -> 'horarios', '[]'::jsonb)
        from jsonb_array_elements(meta -> 'dependencias') d;
    end if;

    update public."Masters" set condominio_id = v_cond where id = new.id;
  end if;

  return new;
end $$;

-- 6. meu_perfil: gestor = papel SINDICO, profissional, lista de condomínios -------------------------
create or replace function public.meu_perfil() returns jsonb
language plpgsql stable security definer set search_path = '' as $function$
declare
  uid uuid := auth.uid();
  r   jsonb;
begin
  if uid is null then
    return null;
  end if;

  select jsonb_build_object('id', d.id, 'nome', d.nome, 'papel', 'DEV', 'status', 'ATIVO', 'condominio_id', null)
    into r
  from public.desenvolvedores d
  where d.id = uid;

  if r is null then
    select jsonb_build_object(
             'id', m.id, 'nome', m.nome, 'papel', 'MASTER',
             'status', coalesce(c.status, 'ATIVO'), 'motivo_recusa', c.motivo_recusa,
             'condominio_id', coalesce(c.id, m.condominio_id),
             'telefone', m.telefone, 'cpf', m.cpf_ou_cnpj)
      into r
    from public."Masters" m
    left join public."Condominios" c on c.master_id = m.id
    where m.id = uid
    limit 1;
  end if;

  if r is null then
    select jsonb_build_object(
             'id', f.id, 'nome', f.nome, 'papel', 'FUNCIONARIO', 'status', f.status,
             'condominio_id', f.condominio_id,
             'precisa_trocar_senha', f.precisa_trocar_senha, 'foto', f.foto, 'porteiro', f.porteiro,
             'especialidades', coalesce(
               (select jsonb_agg(e.categoria order by e.categoria)
                from public.funcionario_especialidades e where e.funcionario_id = f.id),
               '[]'::jsonb))
      into r
    from public."Funcionarios" f
    where f.id = uid;
  end if;

  if r is null then
    select jsonb_build_object(
             'id', p.id, 'nome', p.nome, 'papel', 'SINDICO', 'status', 'ATIVO', 'profissional', true,
             'usuario', p.usuario, 'telefone', p.telefone, 'foto', p.foto,
             'condominios', coalesce(lista.itens, '[]'::jsonb),
             'condominio_id', lista.primeiro)
      into r
    from public.sindicos_profissionais p
    left join lateral (
      select jsonb_agg(jsonb_build_object('id', c.id, 'nome', c.nome) order by c.nome) as itens,
             (array_agg(c.id order by c.nome))[1] as primeiro
        from public."Gestao_Sindicos" g
        join public."Condominios" c on c.id = g.condominio_id and c.status = 'ATIVO'
       where g.sindico_id = p.id and g.ativo
    ) lista on true
    where p.id = uid;
  end if;

  if r is null then
    select jsonb_build_object(
             'id', m.id, 'nome', m.nome,
             'papel', case when exists (
                        select 1 from public."Gestao_Sindicos" g
                        where g.sindico_id = m.id and g.condominio_id = m.condominio_id and g.ativo)
                      then 'SINDICO' else 'MORADOR' end,
             'status', m.status, 'condominio_id', m.condominio_id,
             'telefone', m.telefone, 'cpf', m.cpf, 'bloco', m.bloco, 'apartamento', m.apartamento)
      into r
    from public."Moradores" m
    where m.id = uid;
  end if;

  if r is null then
    return null;
  end if;

  return r || jsonb_build_object(
    'email', (select u.email from auth.users u where u.id = uid),
    'condominio_nome', (select c.nome from public."Condominios" c where c.id = (r ->> 'condominio_id')::bigint));
end;
$function$;

-- 7. Foto do perfil do gestor (pública para leitura; cada um grava só na própria pasta) -------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('gestores', 'gestores', true, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;
create policy gestores_foto_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'gestores' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy gestores_foto_update on storage.objects for update to authenticated
  using (bucket_id = 'gestores' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy gestores_foto_delete on storage.objects for delete to authenticated
  using (bucket_id = 'gestores' and (storage.foldername(name))[1] = (select auth.uid())::text);
