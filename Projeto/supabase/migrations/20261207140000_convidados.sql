-- Convidados liberados por 24 h: o morador monta uma lista (nome + CPF); a portaria vê as liberações válidas por
-- apartamento. ADITIVA: tabelas e funções novas. CPFs apagados 30 dias depois do vencimento.

create table if not exists public.liberacoes (
  id            bigint generated always as identity primary key,
  condominio_id bigint not null references public."Condominios"(id) on delete cascade,
  morador_id    uuid references auth.users(id) on delete set null,
  bloco         text not null,     -- no padrão: maiúsculas, sem espaços nas pontas
  apartamento   text not null,
  criada_em     timestamptz not null default now(),
  expira_em     timestamptz not null,
  cancelada_em  timestamptz
);
create index if not exists liberacoes_condominio_expira on public.liberacoes (condominio_id, expira_em);

create table if not exists public.liberacao_convidados (
  id           bigint generated always as identity primary key,
  liberacao_id bigint not null references public.liberacoes(id) on delete cascade,
  nome         text not null check (char_length(btrim(nome)) between 2 and 120),
  cpf          text check (cpf ~ '^[0-9]{11}$'),   -- null depois de apagado (30 dias após vencer)
  criado_em    timestamptz not null default now()
);
create index if not exists liberacao_convidados_liberacao on public.liberacao_convidados (liberacao_id);

-- Quem lê: o próprio apartamento (sempre) ou gestão/porteiro do condomínio enquanto a liberação vale
create or replace function private.pode_ver_liberacao(l public.liberacoes) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.mora_na_unidade(l.condominio_id, l.bloco, l.apartamento)
      or ((private.is_gestor(l.condominio_id) or private.is_porteiro(l.condominio_id))
          and l.cancelada_em is null and l.expira_em > now());
$$;

alter table public.liberacoes enable row level security;
alter table public.liberacao_convidados enable row level security;
revoke all on public.liberacoes, public.liberacao_convidados from anon;
grant select on public.liberacoes, public.liberacao_convidados to authenticated;
drop policy if exists liberacoes_select on public.liberacoes;
create policy liberacoes_select on public.liberacoes for select to authenticated using (private.pode_ver_liberacao(liberacoes));
drop policy if exists liberacao_convidados_select on public.liberacao_convidados;
create policy liberacao_convidados_select on public.liberacao_convidados for select to authenticated
  using (exists (select 1 from public.liberacoes l where l.id = liberacao_convidados.liberacao_id and private.pode_ver_liberacao(l)));

-- Confere e grava a lista (nome 2–120, CPF com 11 números, sem palavrões); total por liberação até 50
create or replace function private.gravar_convidados(p_liberacao bigint, p_convidados jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c      jsonb;
  v_nome text;
  v_cpf  text;
begin
  if jsonb_typeof(p_convidados) is distinct from 'array' or jsonb_array_length(p_convidados) = 0 then
    raise exception 'Adicione pelo menos um convidado.' using errcode = '23514', hint = 'lista';
  end if;
  if jsonb_array_length(p_convidados) + (select count(*) from public.liberacao_convidados where liberacao_id = p_liberacao) > 50 then
    raise exception 'Uma liberação aceita até 50 convidados.' using errcode = '23514', hint = 'lista';
  end if;
  for c in select * from jsonb_array_elements(p_convidados) loop
    v_nome := btrim(coalesce(c ->> 'nome', ''));
    v_cpf  := regexp_replace(coalesce(c ->> 'cpf', ''), '\D', '', 'g');
    if char_length(v_nome) < 2 then
      raise exception 'Informe o nome de cada convidado.' using errcode = '23514', hint = 'nome';
    end if;
    if v_cpf !~ '^[0-9]{11}$' then
      raise exception 'O CPF de % precisa ter 11 números.', v_nome using errcode = '23514', hint = 'cpf';
    end if;
    if private.contem_palavrao(v_nome) then
      raise exception 'O nome % tem palavras não permitidas.', v_nome using errcode = '23514', hint = 'palavrao';
    end if;
    insert into public.liberacao_convidados (liberacao_id, nome, cpf) values (p_liberacao, v_nome, v_cpf);
  end loop;
end $$;
revoke all on function private.gravar_convidados(bigint, jsonb) from public, anon, authenticated;

create or replace function public.criar_liberacao(p_convidados jsonb) returns bigint
language plpgsql security definer set search_path = '' as $$
declare
  u    record;
  v_id bigint;
begin
  select * into u from private.minha_unidade();
  if u.apartamento is null then
    raise exception 'Só moradores liberam convidados.' using errcode = '42501';
  end if;
  insert into public.liberacoes (condominio_id, morador_id, bloco, apartamento, criada_em, expira_em)
  values (u.condominio_id, auth.uid(), u.bloco, u.apartamento, now(), now() + interval '24 hours')
  returning id into v_id;
  perform private.gravar_convidados(v_id, p_convidados);
  return v_id;
end $$;

create or replace function public.adicionar_convidados(p_liberacao bigint, p_convidados jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  l record;
  u record;
begin
  select * into l from public.liberacoes where id = p_liberacao for update;
  select * into u from private.minha_unidade();
  if l.id is null or u.apartamento is null
     or l.condominio_id <> u.condominio_id or l.bloco <> u.bloco or l.apartamento <> u.apartamento then
    raise exception 'Só o apartamento que liberou pode adicionar convidados.' using errcode = '42501';
  end if;
  if l.cancelada_em is not null or l.expira_em <= now() then
    raise exception 'Esta liberação não vale mais. Crie uma nova.' using errcode = '23514', hint = 'vencida';
  end if;
  perform private.gravar_convidados(p_liberacao, p_convidados);
end $$;

create or replace function public.cancelar_liberacao(p_id bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare
  l record;
  u record;
begin
  select * into l from public.liberacoes where id = p_id for update;
  select * into u from private.minha_unidade();
  if l.id is null or u.apartamento is null
     or l.condominio_id <> u.condominio_id or l.bloco <> u.bloco or l.apartamento <> u.apartamento then
    raise exception 'Só o apartamento que liberou pode cancelar.' using errcode = '42501';
  end if;
  if l.cancelada_em is null and l.expira_em > now() then
    update public.liberacoes set cancelada_em = now() where id = p_id;
  end if;
end $$;

revoke all on function public.criar_liberacao(jsonb) from public, anon;
revoke all on function public.adicionar_convidados(bigint, jsonb) from public, anon;
revoke all on function public.cancelar_liberacao(bigint) from public, anon;
grant execute on function public.criar_liberacao(jsonb) to authenticated;
grant execute on function public.adicionar_convidados(bigint, jsonb) to authenticated;
grant execute on function public.cancelar_liberacao(bigint) to authenticated;

-- CPFs apagados 30 dias depois do vencimento (ou do cancelamento); roda todo dia às 3h15 (UTC)
create or replace function private.apagar_cpfs_convidados() returns void
language sql security definer set search_path = '' as $$
  update public.liberacao_convidados c set cpf = null
    from public.liberacoes l
   where l.id = c.liberacao_id and c.cpf is not null
     and least(l.expira_em, coalesce(l.cancelada_em, l.expira_em)) < now() - interval '30 days';
$$;
select cron.schedule('convidados-apagar-cpf', '15 3 * * *', 'select private.apagar_cpfs_convidados()');
