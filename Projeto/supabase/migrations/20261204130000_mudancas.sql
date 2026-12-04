-- Agendamento de mudança: o síndico/Master define dias e horário; o morador escolhe o dia (um dia ocupado vale
-- para o bloco); o síndico anuncia no mural quando quiser. ADITIVA: tabelas e funções novas.

-- Configuração por condomínio (0 = domingo … 6 = sábado)
create table if not exists public.mudanca_config (
  condominio_id bigint primary key references public."Condominios"(id) on delete cascade,
  dias_semana   smallint[] not null check (cardinality(dias_semana) between 1 and 7 and dias_semana <@ array[0,1,2,3,4,5,6]::smallint[]),
  inicio        time not null,
  fim           time not null,
  check (fim > inicio)
);
alter table public.mudanca_config enable row level security;
revoke all on public.mudanca_config from anon;
grant select, insert, update, delete on public.mudanca_config to authenticated;
drop policy if exists mudanca_config_select on public.mudanca_config;
create policy mudanca_config_select on public.mudanca_config for select to authenticated using (private.is_membro(condominio_id));
drop policy if exists mudanca_config_insert on public.mudanca_config;
create policy mudanca_config_insert on public.mudanca_config for insert to authenticated with check (private.is_gestor(condominio_id));
drop policy if exists mudanca_config_update on public.mudanca_config;
create policy mudanca_config_update on public.mudanca_config for update to authenticated
  using (private.is_gestor(condominio_id)) with check (private.is_gestor(condominio_id));
drop policy if exists mudanca_config_delete on public.mudanca_config;
create policy mudanca_config_delete on public.mudanca_config for delete to authenticated using (private.is_gestor(condominio_id));

-- Mudanças (bloco/apartamento já gravados no padrão: maiúsculas, sem espaços nas pontas)
create table if not exists public.mudancas (
  id            bigint generated always as identity primary key,
  condominio_id bigint not null references public."Condominios"(id) on delete cascade,
  morador_id    uuid references auth.users(id) on delete set null,
  bloco         text not null,
  apartamento   text not null,
  data          date not null,
  status        text not null default 'agendada' check (status in ('agendada', 'cancelada')),
  created_at    timestamptz not null default now(),
  cancelada_em  timestamptz,
  aviso_id      bigint references public.avisos(id) on delete set null
);
-- Um dia ocupado por bloco (só entre as agendadas)
create unique index if not exists mudancas_dia_do_bloco on public.mudancas (condominio_id, bloco, data) where status = 'agendada';
create index if not exists mudancas_condominio_data on public.mudancas (condominio_id, data);
alter table public.mudancas enable row level security;
revoke all on public.mudancas from anon;
grant select on public.mudancas to authenticated;
drop policy if exists mudancas_select on public.mudancas;
create policy mudancas_select on public.mudancas for select to authenticated
  using (private.is_gestor(condominio_id) or private.mora_na_unidade(condominio_id, bloco, apartamento));

-- "8h" / "8h30"
create or replace function private.hora_texto(t time) returns text
language sql immutable set search_path = '' as $$
  select case when extract(minute from t) = 0 then to_char(t, 'FMHH24"h"') else to_char(t, 'FMHH24"h"MI') end;
$$;

-- Unidade de quem chama (morador ATIVO), no padrão de comparação
create or replace function private.minha_unidade() returns table (condominio_id bigint, bloco text, apartamento text, nome text)
language sql stable security definer set search_path = '' as $$
  select m.condominio_id, upper(btrim(coalesce(m.bloco, ''))), upper(btrim(m.apartamento)), m.nome::text
    from public."Moradores" m where m.id = auth.uid() and m.status = 'ATIVO';
$$;

create or replace function public.agendar_mudanca(p_data date) returns bigint
language plpgsql security definer set search_path = '' as $$
declare
  u    record;
  c    record;
  v_id bigint;
  d    uuid;
begin
  select * into u from private.minha_unidade();
  if u.apartamento is null then
    raise exception 'Só moradores agendam mudança.' using errcode = '42501';
  end if;
  select * into c from public.mudanca_config where condominio_id = u.condominio_id;
  if c.condominio_id is null then
    raise exception 'Agendamento de mudança ainda não liberado pela administração.' using errcode = '23514', hint = 'sem_config';
  end if;
  if p_data is null or p_data <= private.hoje_br() or p_data > private.hoje_br() + 60 then
    raise exception 'Escolha um dia entre amanhã e os próximos 60 dias.' using errcode = '23514', hint = 'data';
  end if;
  if not (extract(dow from p_data)::smallint = any (c.dias_semana)) then
    raise exception 'Não há mudanças neste dia da semana.' using errcode = '23514', hint = 'data';
  end if;

  -- um agendamento por vez por apartamento (trava para dois moradores do mesmo apartamento ao mesmo tempo)
  perform pg_advisory_xact_lock(hashtext(format('mudanca:%s:%s:%s', u.condominio_id, u.bloco, u.apartamento)));
  if exists (select 1 from public.mudancas x
              where x.condominio_id = u.condominio_id and x.bloco = u.bloco and x.apartamento = u.apartamento
                and x.status = 'agendada' and x.data >= private.hoje_br()) then
    raise exception 'Seu apartamento já tem uma mudança agendada. Cancele-a para escolher outro dia.' using errcode = '23514', hint = 'ja_agendada';
  end if;

  begin
    insert into public.mudancas (condominio_id, morador_id, bloco, apartamento, data)
    values (u.condominio_id, auth.uid(), u.bloco, u.apartamento, p_data)
    returning id into v_id;
  exception when unique_violation then
    raise exception 'Este dia já está ocupado no seu bloco. Escolha outro.' using errcode = '23505', hint = 'ocupado';
  end;

  for d in select * from private.gestores_para_notificar(u.condominio_id) loop
    perform private.notificar(
      d, u.condominio_id, 'MUDANCA_AGENDADA', 'Mudança agendada',
      format('%s (Bloco %s, Apt %s) agendou mudança para %s.', u.nome, u.bloco, u.apartamento, to_char(p_data, 'DD/MM/YYYY')),
      'mudanca', v_id::text, 'normal', auth.uid(), u.nome);
  end loop;
  return v_id;
end $$;

create or replace function public.cancelar_mudanca(p_id bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare
  x record;
  u record;
  d uuid;
begin
  select * into x from public.mudancas where id = p_id;
  select * into u from private.minha_unidade();
  if x.id is null or u.apartamento is null
     or x.condominio_id <> u.condominio_id or x.bloco <> u.bloco or x.apartamento <> u.apartamento then
    raise exception 'Só o apartamento que agendou pode cancelar.' using errcode = '42501';
  end if;
  if x.status <> 'agendada' or x.data < private.hoje_br() then
    raise exception 'Esta mudança não pode mais ser cancelada.' using errcode = '23514';
  end if;

  update public.mudancas set status = 'cancelada', cancelada_em = now() where id = p_id;
  -- se já estava anunciada, o aviso sai do mural
  if x.aviso_id is not null then
    update public.avisos set expira_em = now() where id = x.aviso_id and expira_em > now();
  end if;

  for d in select * from private.gestores_para_notificar(x.condominio_id) loop
    perform private.notificar(
      d, x.condominio_id, 'MUDANCA_CANCELADA', 'Mudança cancelada',
      format('%s (Bloco %s, Apt %s) cancelou a mudança de %s.%s', u.nome, x.bloco, x.apartamento, to_char(x.data, 'DD/MM/YYYY'),
             case when x.aviso_id is not null then ' O aviso saiu do mural.' else '' end),
      'mudanca', x.id::text, 'normal', auth.uid(), u.nome);
  end loop;
end $$;

-- Dias ocupados no bloco de quem chama (só as datas, nunca quem agendou)
create or replace function public.dias_ocupados_mudanca(p_de date, p_ate date) returns setof date
language sql stable security definer set search_path = '' as $$
  select distinct x.data
    from public.mudancas x join private.minha_unidade() u
      on x.condominio_id = u.condominio_id and x.bloco = u.bloco
   where x.status = 'agendada' and x.data between p_de and p_ate
   order by 1;
$$;

-- Síndico anuncia no mural (sem o apartamento); o aviso sai no fim do horário do dia da mudança
create or replace function public.avisar_mudanca(p_id bigint) returns bigint
language plpgsql security definer set search_path = '' as $$
declare
  x       record;
  c       record;
  v_aviso bigint;
  v_txt   text;
begin
  select * into x from public.mudancas where id = p_id;
  if x.id is null or not private.is_gestor(x.condominio_id) then
    raise exception 'Só o síndico ou o Master anunciam mudanças.' using errcode = '42501';
  end if;
  if x.status <> 'agendada' or x.data < private.hoje_br() then
    raise exception 'Esta mudança foi cancelada ou já passou.' using errcode = '23514';
  end if;
  if x.aviso_id is not null then
    raise exception 'Esta mudança já foi anunciada no mural.' using errcode = '23514', hint = 'ja_avisada';
  end if;
  select * into c from public.mudanca_config where condominio_id = x.condominio_id;

  v_txt := format('Mudança no Bloco %s em %s%s: o elevador de serviço estará em uso.',
                  x.bloco, to_char(x.data, 'DD/MM'),
                  case when c.condominio_id is null then ''
                       else format(', das %s às %s', private.hora_texto(c.inicio), private.hora_texto(c.fim)) end);
  insert into public.avisos (condominio_id, tipo, titulo, conteudo, expira_em)
  values (x.condominio_id, 'aviso', format('Mudança no Bloco %s em %s', x.bloco, to_char(x.data, 'DD/MM')), v_txt,
          ((x.data + coalesce(c.fim, time '23:59')) at time zone 'America/Sao_Paulo'))
  returning id into v_aviso;
  update public.mudancas set aviso_id = v_aviso where id = p_id;
  return v_aviso;
end $$;

revoke all on function public.agendar_mudanca(date) from public, anon;
revoke all on function public.cancelar_mudanca(bigint) from public, anon;
revoke all on function public.dias_ocupados_mudanca(date, date) from public, anon;
revoke all on function public.avisar_mudanca(bigint) from public, anon;
grant execute on function public.agendar_mudanca(date) to authenticated;
grant execute on function public.cancelar_mudanca(bigint) to authenticated;
grant execute on function public.dias_ocupados_mudanca(date, date) to authenticated;
grant execute on function public.avisar_mudanca(bigint) to authenticated;

-- Bolinha do menu: mudanças futuras ainda não anunciadas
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
    'moradores_pendentes', (select count(*) from public."Moradores" where condominio_id = p_condominio and status = 'PENDENTE'),
    'mudancas_sem_aviso', (select count(*) from public.mudancas m where m.condominio_id = p_condominio and m.status = 'agendada'
                             and m.aviso_id is null and m.data >= private.hoje_br())
  );
end $$;
