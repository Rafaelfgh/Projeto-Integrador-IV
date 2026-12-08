-- Gestor de condomínios informa o CPF (pessoa) ou o CNPJ (empresa dele) no cadastro.
-- ADITIVA: colunas novas; contas de gestor já existentes ficam sem documento.
-- CPF é único (uma pessoa, uma conta); o mesmo CNPJ pode ter vários gestores (mesma empresa).
-- Grava só os números.

alter table public.sindicos_profissionais
  add column if not exists tipo_documento text check (tipo_documento in ('CPF', 'CNPJ')),
  add column if not exists documento text;
alter table public.sindicos_profissionais drop constraint if exists sindicos_profissionais_documento_ok;
alter table public.sindicos_profissionais add constraint sindicos_profissionais_documento_ok check (
  documento is null
  or (tipo_documento = 'CPF'  and documento ~ '^[0-9]{11}$')
  or (tipo_documento = 'CNPJ' and documento ~ '^[0-9]{14}$'));
create unique index if not exists sindicos_profissionais_cpf_unico
  on public.sindicos_profissionais (documento) where tipo_documento = 'CPF';

-- Cadastro: o gestor passa a mandar tipo_documento + documento (obrigatórios: gatilho e constraint abaixo)
create or replace function private.tg_novo_usuario() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  meta    jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_cond  bigint;
begin
  if meta ->> 'tipo' = 'morador' then
    perform private.criar_morador(new.id, meta);

  elsif meta ->> 'tipo' = 'sindico_profissional' then
    insert into public.sindicos_profissionais (id, nome, usuario, telefone, email, tipo_documento, documento)
    values (
      new.id,
      btrim(meta ->> 'nome'),
      lower(regexp_replace(coalesce(meta ->> 'usuario', ''), '[@\s]', '', 'g')),
      nullif(btrim(meta ->> 'telefone'), ''),
      new.email,
      nullif(upper(btrim(coalesce(meta ->> 'tipo_documento', ''))), ''),
      regexp_replace(coalesce(meta ->> 'documento', ''), '\D', '', 'g')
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

-- Novos cadastros precisam do documento (as contas antigas continuam valendo)
create or replace function private.tg_gestor_exige_documento() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.documento is null or new.documento = '' then
    raise exception 'Informe o CPF ou o CNPJ.' using errcode = '23514';
  end if;
  return new;
end $$;
drop trigger if exists trg_gestor_exige_documento on public.sindicos_profissionais;
create trigger trg_gestor_exige_documento before insert on public.sindicos_profissionais
for each row execute function private.tg_gestor_exige_documento();

-- O Master confere o documento ao buscar o gestor pelo @
create or replace function public.buscar_sindico_profissional(p_usuario text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_usuario text := lower(regexp_replace(coalesce(p_usuario, ''), '[@\s]', '', 'g'));
begin
  if not exists (select 1 from public."Condominios" c where c.master_id = auth.uid() and c.status = 'ATIVO') then
    raise exception 'Só o Master de um condomínio aprovado busca gestores.' using errcode = '42501';
  end if;
  return (select jsonb_build_object('id', p.id, 'nome', p.nome, 'usuario', p.usuario, 'foto', p.foto,
                                    'telefone', p.telefone, 'email', p.email,
                                    'tipo_documento', p.tipo_documento, 'documento', p.documento)
            from public.sindicos_profissionais p where p.usuario = v_usuario);
end $$;

-- O próprio gestor só altera foto e telefone (o documento e o @ não mudam por gravação direta)
revoke update on public.sindicos_profissionais from authenticated;
grant update (foto, telefone) on public.sindicos_profissionais to authenticated;
