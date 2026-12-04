-- Enquete sem explicação não repete a pergunta: o texto fica vazio (só enquete pode ter texto vazio).
-- A notificação de uma enquete sem explicação diz "Vote no Mural de Avisos." em vez de repetir o título.

alter table public.avisos drop constraint if exists avisos_conteudo_check;
alter table public.avisos add constraint avisos_conteudo_check
  check (tipo = 'enquete' or char_length(btrim(conteudo::text)) > 0);

-- Enquetes já criadas sem explicação (o texto tinha virado cópia da pergunta)
update public.avisos set conteudo = '' where tipo = 'enquete' and conteudo = titulo;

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
          v_titulo, btrim(coalesce(p_conteudo, '')),
          p_votacao_ate, p_votacao_ate + interval '7 days', coalesce(p_imagens, '{}'))
  returning id into v_id;

  insert into public.enquete_opcoes (aviso_id, texto, ordem)
  select v_id, o, n from unnest(v_opcoes) with ordinality as t(o, n);
  return v_id;
end $$;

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
        case when new.tipo = 'enquete' and btrim(new.conteudo) = '' then 'Vote no Mural de Avisos.'
             else left(new.conteudo, 140) end,
        'aviso', new.id::text, 'normal', new.autor_id, new.autor_nome);
    end if;
  end loop;
  return null;
end;
$function$;
