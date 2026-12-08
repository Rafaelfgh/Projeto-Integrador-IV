-- Enquetes no Mural de Avisos e Eventos: um voto por apartamento, voto secreto.
-- ADITIVA: tipo novo em avisos ('enquete'), coluna votacao_ate e duas tabelas novas. Aviso/evento não mudam.

alter table public.avisos drop constraint if exists avisos_tipo_check;
alter table public.avisos add constraint avisos_tipo_check check (tipo = any (array['aviso', 'evento', 'enquete']));
alter table public.avisos add column if not exists votacao_ate timestamptz;

create table if not exists public.enquete_opcoes (
  id       bigint generated always as identity primary key,
  aviso_id bigint not null references public.avisos(id) on delete cascade,
  texto    text not null check (char_length(btrim(texto)) between 1 and 120),
  ordem    smallint not null
);
create index if not exists enquete_opcoes_aviso on public.enquete_opcoes (aviso_id);
alter table public.enquete_opcoes enable row level security;
revoke all on public.enquete_opcoes from anon;
grant select on public.enquete_opcoes to authenticated;
drop policy if exists enquete_opcoes_select on public.enquete_opcoes;
create policy enquete_opcoes_select on public.enquete_opcoes for select to authenticated
  using (exists (select 1 from public.avisos a where a.id = enquete_opcoes.aviso_id and private.is_membro(a.condominio_id)));

-- Voto secreto: ninguém lê esta tabela (sem políticas); só as funções abaixo
create table if not exists public.enquete_votos (
  aviso_id      bigint not null references public.avisos(id) on delete cascade,
  opcao_id      bigint not null references public.enquete_opcoes(id) on delete cascade,
  condominio_id bigint not null,
  bloco         text not null,
  apartamento   text not null,
  morador_id    uuid,
  created_at    timestamptz not null default now(),
  primary key (aviso_id, bloco, apartamento)
);
alter table public.enquete_votos enable row level security;
revoke all on public.enquete_votos from anon, authenticated;

-- Criar (gestão): 2 a 6 opções sem repetir; fica no mural 7 dias depois da votação para todos verem o resultado
create or replace function public.criar_enquete(p_condominio bigint, p_titulo text, p_conteudo text, p_opcoes text[],
                                                p_votacao_ate timestamptz, p_imagens text[] default '{}'::text[])
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  v_opcoes text[];
  v_id     bigint;
  v_titulo text := btrim(coalesce(p_titulo, ''));
begin
  if not private.is_gestor(p_condominio) then
    raise exception 'Só o síndico ou o Master criam enquetes.' using errcode = '42501';
  end if;
  select array_agg(btrim(o) order by n) into v_opcoes
    from unnest(coalesce(p_opcoes, '{}')) with ordinality as t(o, n)
   where btrim(o) <> '';
  if v_titulo = '' then
    raise exception 'Escreva a pergunta da enquete.' using errcode = '23514';
  end if;
  if coalesce(cardinality(v_opcoes), 0) not between 2 and 6 then
    raise exception 'A enquete precisa de 2 a 6 opções.' using errcode = '23514', hint = 'opcoes';
  end if;
  if (select count(distinct lower(o)) from unnest(v_opcoes) o) <> cardinality(v_opcoes) then
    raise exception 'Há opções repetidas.' using errcode = '23514', hint = 'opcoes';
  end if;
  if p_votacao_ate is null or p_votacao_ate <= now() then
    raise exception 'A votação precisa terminar numa data futura.' using errcode = '23514', hint = 'prazo';
  end if;

  insert into public.avisos (condominio_id, autor_id, autor_nome, tipo, titulo, conteudo, votacao_ate, expira_em, imagens)
  values (p_condominio, auth.uid(), coalesce(private.nome_usuario(auth.uid()), 'Administração'), 'enquete',
          v_titulo, coalesce(nullif(btrim(coalesce(p_conteudo, '')), ''), v_titulo),
          p_votacao_ate, p_votacao_ate + interval '7 days', coalesce(p_imagens, '{}'))
  returning id into v_id;

  insert into public.enquete_opcoes (aviso_id, texto, ordem)
  select v_id, o, n from unnest(v_opcoes) with ordinality as t(o, n);
  return v_id;
end $$;

-- Votar: morador ATIVO do condomínio, uma vez por apartamento, com a votação aberta
create or replace function public.votar_enquete(p_aviso bigint, p_opcao bigint)
returns void language plpgsql security definer set search_path = '' as $$
declare
  a record;
  m record;
begin
  select id, condominio_id, tipo, votacao_ate, expira_em into a from public.avisos where id = p_aviso;
  if a.id is null or a.tipo <> 'enquete' then
    raise exception 'Enquete não encontrada.' using errcode = 'P0002';
  end if;
  select bloco, apartamento into m from public."Moradores"
   where id = auth.uid() and condominio_id = a.condominio_id and status = 'ATIVO';
  if m.apartamento is null then
    raise exception 'Só os moradores votam (um voto por apartamento).' using errcode = '42501';
  end if;
  if a.votacao_ate <= now() or a.expira_em <= now() then
    raise exception 'A votação desta enquete já terminou.' using errcode = '23514', hint = 'encerrada';
  end if;
  if not exists (select 1 from public.enquete_opcoes o where o.id = p_opcao and o.aviso_id = p_aviso) then
    raise exception 'Opção inválida.' using errcode = '23514';
  end if;

  insert into public.enquete_votos (aviso_id, opcao_id, condominio_id, bloco, apartamento, morador_id)
  values (p_aviso, p_opcao, a.condominio_id, m.bloco, m.apartamento, auth.uid())
  on conflict (aviso_id, bloco, apartamento) do nothing;
  if not found then
    raise exception 'Seu apartamento já votou nesta enquete.' using errcode = '23505', hint = 'ja_votou';
  end if;
end $$;

-- Resultado: a contagem aparece para a gestão, para quem (o apartamento) já votou e para todos depois de fechar
create or replace function public.resultado_enquete(p_aviso bigint)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  a        record;
  m        record;
  v_gestor boolean;
  v_aberta boolean;
  v_voto   bigint;
  v_mostra boolean;
begin
  select id, condominio_id, tipo, votacao_ate, expira_em into a from public.avisos where id = p_aviso;
  if a.id is null or a.tipo <> 'enquete' then
    raise exception 'Enquete não encontrada.' using errcode = 'P0002';
  end if;
  v_gestor := private.is_gestor(a.condominio_id);
  if not v_gestor and not (private.is_membro(a.condominio_id) and a.expira_em > now()) then
    raise exception 'Sem acesso a esta enquete.' using errcode = '42501';
  end if;

  v_aberta := a.votacao_ate > now() and a.expira_em > now();
  select bloco, apartamento into m from public."Moradores"
   where id = auth.uid() and condominio_id = a.condominio_id and status = 'ATIVO';
  if m.apartamento is not null then
    select v.opcao_id into v_voto from public.enquete_votos v
     where v.aviso_id = p_aviso and v.bloco = m.bloco and v.apartamento = m.apartamento;
  end if;
  v_mostra := v_gestor or v_voto is not null or not v_aberta;

  return jsonb_build_object(
    'aberta', v_aberta,
    'votacao_ate', a.votacao_ate,
    'pode_votar', v_aberta and m.apartamento is not null and v_voto is null,
    'voto_do_apartamento', v_voto,
    'mostra_resultado', v_mostra,
    'total', case when v_mostra then (select count(*) from public.enquete_votos v where v.aviso_id = p_aviso) end,
    'opcoes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', o.id, 'texto', o.texto,
               'votos', case when v_mostra then (select count(*) from public.enquete_votos v where v.opcao_id = o.id) end)
             order by o.ordem)
        from public.enquete_opcoes o where o.aviso_id = p_aviso), '[]'::jsonb));
end $$;

revoke all on function public.criar_enquete(bigint, text, text, text[], timestamptz, text[]) from public, anon;
revoke all on function public.votar_enquete(bigint, bigint) from public, anon;
revoke all on function public.resultado_enquete(bigint) from public, anon;
grant execute on function public.criar_enquete(bigint, text, text, text[], timestamptz, text[]) to authenticated;
grant execute on function public.votar_enquete(bigint, bigint) to authenticated;
grant execute on function public.resultado_enquete(bigint) to authenticated;

-- Notificação de publicação: "Nova enquete: …"
create or replace function private.tg_aviso_criado() returns trigger
language plpgsql security definer set search_path = '' as $function$
declare
  destino uuid;
begin
  for destino in
    select m.id from public."Moradores" m
    where m.condominio_id = new.condominio_id and m.status = 'ATIVO'
    union
    select f.id from public."Funcionarios" f
    where f.condominio_id = new.condominio_id and f.status = 'ATIVO'
  loop
    if destino is distinct from new.autor_id then
      perform private.notificar(
        destino, new.condominio_id, 'NOVO_AVISO',
        case new.tipo when 'evento' then 'Novo evento: ' when 'enquete' then 'Nova enquete: ' else 'Novo aviso: ' end || new.titulo,
        left(new.conteudo, 140),
        'aviso', new.id::text, 'normal', new.autor_id, new.autor_nome);
    end if;
  end loop;
  return null;
end;
$function$;
