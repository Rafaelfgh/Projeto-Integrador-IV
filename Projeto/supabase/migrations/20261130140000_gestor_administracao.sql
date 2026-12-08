-- Aba Administração e Central do gestor. ADITIVA: funções novas; contadores_gestao() antigo fica igual.
-- O síndico (morador ou gestor) passa a ter os poderes do Master em blocos, dependências e funcionários.

revoke all on public.sindicos_profissionais from anon;

-- Síndico com poder de Master ------------------------------------------------------------------
drop policy if exists blocos_insert on public.blocos;
create policy blocos_insert on public.blocos for insert to authenticated with check (private.is_gestor(condominio_id));
drop policy if exists blocos_delete on public.blocos;
create policy blocos_delete on public.blocos for delete to authenticated using (private.is_gestor(condominio_id));
drop policy if exists dependencias_insert on public.dependencias;
create policy dependencias_insert on public.dependencias for insert to authenticated with check (private.is_gestor(condominio_id));
drop policy if exists dependencias_update on public.dependencias;
create policy dependencias_update on public.dependencias for update to authenticated
  using (private.is_gestor(condominio_id)) with check (private.is_gestor(condominio_id));
drop policy if exists funcionarios_insert on public."Funcionarios";
create policy funcionarios_insert on public."Funcionarios" for insert to authenticated with check (private.is_gestor(condominio_id));
drop policy if exists funcionarios_update on public."Funcionarios";
create policy funcionarios_update on public."Funcionarios" for update to authenticated
  using (private.is_gestor(condominio_id)) with check (private.is_gestor(condominio_id));
drop policy if exists funcionarios_delete on public."Funcionarios";
create policy funcionarios_delete on public."Funcionarios" for delete to authenticated using (private.is_gestor(condominio_id));

create or replace function public.remover_dependencia(p_dependencia bigint) returns integer
language plpgsql security definer set search_path = '' as $$
declare
  dep record;
  r   record;
  qtd integer := 0;
begin
  select id, nome, condominio_id into dep from public.dependencias where id = p_dependencia;
  if dep.id is null or not private.is_gestor(dep.condominio_id) then
    raise exception 'Só o síndico ou o master removem dependências.' using errcode = '42501';
  end if;

  for r in
    select id, morador_id, data, inicio, fim from public.reservas
     where dependencia_id = dep.id and status = 'ativa' and data >= private.hoje_br()
  loop
    perform private.notificar(
      r.morador_id, dep.condominio_id, 'RESERVA_CANCELADA', 'Reserva cancelada',
      format('A dependência "%s" foi removida pela administração, e a sua reserva de %s%s foi cancelada.',
             dep.nome, to_char(r.data, 'DD/MM/YYYY'),
             case when r.inicio is null then '' else ' (' || to_char(r.inicio, 'HH24:MI') || ' às ' || to_char(r.fim, 'HH24:MI') || ')' end),
      'reserva', null, 'normal', null, 'Administração');
    qtd := qtd + 1;
  end loop;

  delete from public.reservas where dependencia_id = dep.id;
  delete from public.dependencias where id = dep.id;
  return qtd;
end $$;

-- Busca do gestor pelo @ (só quem administra algum condomínio) ---------------------------------------
create or replace function public.buscar_sindico_profissional(p_usuario text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_usuario text := lower(regexp_replace(coalesce(p_usuario, ''), '[@\s]', '', 'g'));
begin
  if not exists (select 1 from public."Condominios" c where c.master_id = auth.uid())
     and not exists (select 1 from public."Gestao_Sindicos" g where g.sindico_id = auth.uid() and g.ativo) then
    raise exception 'Só a administração do condomínio busca gestores.' using errcode = '42501';
  end if;
  return (select jsonb_build_object('id', p.id, 'nome', p.nome, 'usuario', p.usuario, 'foto', p.foto,
                                    'telefone', p.telefone, 'email', p.email)
            from public.sindicos_profissionais p where p.usuario = v_usuario);
end $$;

-- Nomear / revogar síndico (só o Master; um por vez) -------------------------------------------------
create or replace function public.nomear_sindico(p_condominio bigint, p_morador_id uuid default null, p_usuario text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_gestor uuid;
begin
  if not private.is_master(p_condominio) then
    raise exception 'Só o master nomeia o síndico.' using errcode = '42501';
  end if;
  if num_nonnulls(p_morador_id, nullif(btrim(p_usuario), '')) <> 1 then
    raise exception 'Escolha um morador ou um gestor de condomínios.';
  end if;
  if exists (select 1 from public."Gestao_Sindicos" g where g.condominio_id = p_condominio and g.ativo) then
    raise exception 'Este condomínio já tem síndico. Revogue o atual antes de nomear outro.' using hint = 'ja_tem_sindico';
  end if;

  if p_morador_id is not null then
    if not exists (select 1 from public."Moradores" m
                    where m.id = p_morador_id and m.condominio_id = p_condominio and m.status = 'ATIVO') then
      raise exception 'Morador não encontrado neste condomínio.';
    end if;
    insert into public."Gestao_Sindicos" (condominio_id, morador_id, sindico_id, tipo, ativo)
    values (p_condominio, p_morador_id, p_morador_id, 'morador', true);
  else
    select id into v_gestor from public.sindicos_profissionais
     where usuario = lower(regexp_replace(p_usuario, '[@\s]', '', 'g'));
    if v_gestor is null then raise exception 'Gestor de condomínios não encontrado.'; end if;
    insert into public."Gestao_Sindicos" (condominio_id, sindico_id, tipo, ativo)
    values (p_condominio, v_gestor, 'profissional', true);
  end if;
end $$;

create or replace function public.revogar_sindico(p_condominio bigint) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_master(p_condominio) then
    raise exception 'Só o master revoga o síndico.' using errcode = '42501';
  end if;
  update public."Gestao_Sindicos" set ativo = false where condominio_id = p_condominio and ativo;
  if not found then raise exception 'Este condomínio está sem síndico.'; end if;
end $$;

-- Contadores de um condomínio (o gestor tem vários; o antigo contava tudo o que a pessoa enxerga) -----
create or replace function public.contadores_do_condominio(p_condominio bigint) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  if not private.is_gestor(p_condominio) then
    raise exception 'Sem acesso a este condomínio.' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'analise',  (select count(*) from public."Ocorrencias" where condominio_id = p_condominio and status = 'Em Análise' and privacidade = 'mural'),
    'pessoais', (select count(*) from public."Ocorrencias" where condominio_id = p_condominio and status = 'Em Análise' and privacidade = 'pessoal'),
    'abertas_paradas', (select count(*) from public."Ocorrencias" where condominio_id = p_condominio and status = 'Aberta' and created_at < now() - interval '2 days'),
    'andamento_parados', (select count(*) from public."Ocorrencias" where condominio_id = p_condominio and status = 'Em Andamento' and andamento_em < now() - interval '2 days'),
    'urgentes', (select count(*) from public."Ocorrencias" where condominio_id = p_condominio and urgente and status <> 'Resolvida'),
    'reclamacoes_abertas', (select count(*) from public."Reclamacoes" r where r.condominio_id = p_condominio and r.respondida_em is null and private.is_sindico(p_condominio)),
    'moradores_pendentes', (select count(*) from public."Moradores" where condominio_id = p_condominio and status = 'PENDENTE')
  );
end $$;

-- Central do gestor: um item por condomínio em que ele é síndico ativo ------------------------------
create or replace function public.central_do_gestor() returns jsonb
language sql stable set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', c.id, 'nome', c.nome,
           'analise',  (select count(*) from public."Ocorrencias" o where o.condominio_id = c.id and o.status = 'Em Análise' and o.privacidade = 'mural'),
           'pessoais', (select count(*) from public."Ocorrencias" o where o.condominio_id = c.id and o.status = 'Em Análise' and o.privacidade = 'pessoal'),
           'abertas_paradas', (select count(*) from public."Ocorrencias" o where o.condominio_id = c.id and o.status = 'Aberta' and o.created_at < now() - interval '2 days'),
           'andamento_parados', (select count(*) from public."Ocorrencias" o where o.condominio_id = c.id and o.status = 'Em Andamento' and o.andamento_em < now() - interval '2 days'),
           'urgentes', (select count(*) from public."Ocorrencias" o where o.condominio_id = c.id and o.urgente and o.status <> 'Resolvida')
         ) order by c.nome), '[]'::jsonb)
    from public."Gestao_Sindicos" g
    join public."Condominios" c on c.id = g.condominio_id and c.status = 'ATIVO'
   where g.sindico_id = auth.uid() and g.ativo;
$$;

revoke all on function public.buscar_sindico_profissional(text) from public, anon;
revoke all on function public.nomear_sindico(bigint, uuid, text) from public, anon;
revoke all on function public.revogar_sindico(bigint) from public, anon;
revoke all on function public.contadores_do_condominio(bigint) from public, anon;
revoke all on function public.central_do_gestor() from public, anon;
grant execute on function public.buscar_sindico_profissional(text) to authenticated;
grant execute on function public.nomear_sindico(bigint, uuid, text) to authenticated;
grant execute on function public.revogar_sindico(bigint) to authenticated;
grant execute on function public.contadores_do_condominio(bigint) to authenticated;
grant execute on function public.central_do_gestor() to authenticated;
