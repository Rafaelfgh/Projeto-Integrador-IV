-- Categoria "Geral" (qualquer funcionário atende), que vai substituir "Áreas Comuns", e aviso/evento fixado.
-- ADITIVA e sem efeito no site oficial: "Geral" entra INATIVA (o site no ar lista só as ativas; a versão de
-- teste mostra "Geral" e esconde "Áreas Comuns" na própria tela). A troca de verdade — desativar
-- "Áreas Comuns", mover as ocorrências e as especialidades — fica em
-- supabase/corte-main/20261203_geral_troca_areas_comuns.sql, para rodar quando isso for para a main.

-- 1. Categoria Geral -----------------------------------------------------------------------------
insert into public.categorias_ocorrencia (slug, nome, descricao, icone, ordem, ativo)
values ('geral', 'Geral', 'Qualquer funcionário pode atender', '📋', 7, false)
on conflict (slug) do nothing;

-- O funcionário atende a categoria: "Geral" é de todos; as outras, pela especialidade
create or replace function private.atende_categoria(uid uuid, cat text) returns boolean
language sql stable security definer set search_path = '' as $$
  select cat = 'geral'
      or exists (select 1 from public.funcionario_especialidades e where e.funcionario_id = uid and e.categoria = cat);
$$;

drop policy if exists ocorrencias_update_funcionario on public."Ocorrencias";
create policy ocorrencias_update_funcionario on public."Ocorrencias" for update to authenticated
  using (private.is_funcionario(condominio_id) and (
           atribuido_a = (select auth.uid())
           or (atribuido_a is null and privacidade::text = 'mural'
               and status::text = any (array['Aberta', 'Em Andamento'])
               and private.atende_categoria((select auth.uid()), categoria))))
  with check (private.is_funcionario(condominio_id));

create or replace function public.convocar_sindico(p_ocorrencia_id bigint, p_mensagem text default null::text)
returns void language plpgsql security definer set search_path = '' as $function$
declare
  uid     uuid := auth.uid();
  oc      record;
  nome    text;
  motivo  text := nullif(btrim(coalesce(p_mensagem, '')), '');
  destino uuid;
begin
  select o.id, o.titulo, o.condominio_id, o.atribuido_a, o.privacidade, o.categoria, o.status
    into oc
  from public."Ocorrencias" o
  where o.id = p_ocorrencia_id;

  if oc.id is null
     or not private.is_funcionario(oc.condominio_id)
     or not (oc.atribuido_a = uid
             or (oc.atribuido_a is null and oc.privacidade = 'mural'
                 and private.atende_categoria(uid, oc.categoria))) then
    raise exception 'Sem permissão para esta ocorrência' using errcode = '42501';
  end if;
  -- Pessoal: o síndico já analisou e encaminhou ao funcionário; não volta para análise
  if oc.privacidade = 'pessoal' then
    raise exception 'Ocorrência pessoal já foi analisada pelo síndico' using errcode = '23514';
  end if;
  if oc.status not in ('Aberta', 'Em Andamento') then
    raise exception 'Só é possível pedir análise de ocorrências abertas ou em andamento' using errcode = '23514';
  end if;

  perform set_config('app.convocacao', '1', true);
  perform set_config('app.hist_descricao', coalesce(motivo, ''), true);
  perform set_config('app.hist_evidencias', '[]', true);
  update public."Ocorrencias" set status = 'Em Análise' where id = oc.id;
  perform set_config('app.convocacao', '', true);

  nome := coalesce(private.nome_usuario(uid), 'Funcionário');
  for destino in select * from private.gestores_para_notificar(oc.condominio_id) loop
    perform private.notificar(
      destino, oc.condominio_id, 'ANALISE_SOLICITADA', 'Ocorrência enviada para análise',
      format('%s pediu sua análise em "%s"%s', nome, oc.titulo, coalesce(': ' || motivo, '.')),
      'ocorrencia', oc.id::text, 'urgente', uid, nome);
  end loop;
end;
$function$;

create or replace function private.tg_ocorrencia_criada() returns trigger
language plpgsql security definer set search_path = '' as $function$
declare
  autor     text := coalesce(private.nome_usuario(new.morador_id), 'Morador');
  categoria text := coalesce((select nome from public.categorias_ocorrencia where slug = new.categoria), new.categoria);
  destino   uuid;
  r         record;
begin
  perform private.notificar(
    new.morador_id, new.condominio_id, 'OCORRENCIA_RECEBIDA', 'Ocorrência registrada',
    case when new.privacidade = 'pessoal'
         then format('Sua ocorrência "%s" foi recebida e está em análise pelo síndico.', new.titulo)
         else format('Sua ocorrência "%s" foi registrada e aguarda análise.', new.titulo) end,
    'ocorrencia', new.id::text);

  for destino in select * from private.gestores_para_notificar(new.condominio_id) loop
    if destino is distinct from new.morador_id then
      if new.privacidade = 'pessoal' then
        perform private.notificar(
          destino, new.condominio_id, 'NOVA_OCORRENCIA', 'Nova ocorrência pessoal',
          format('%s (%s) registrou "%s" (%s) no próprio apartamento.',
                 autor, private.unidade_do_morador(new.morador_id), new.titulo, categoria),
          'ocorrencia', new.id::text, 'normal', new.morador_id, autor);
      else
        perform private.notificar(
          destino, new.condominio_id, 'NOVA_OCORRENCIA', 'Nova ocorrência registrada',
          format('%s registrou "%s" (%s).', autor, new.titulo, categoria),
          'ocorrencia', new.id::text, 'normal', new.morador_id, autor);
      end if;
    end if;
  end loop;

  -- Mural: avisa quem atende a categoria (Geral = todos os funcionários ativos)
  if new.privacidade = 'mural' then
    for r in
      select f.id from public."Funcionarios" f
      where f.condominio_id = new.condominio_id and f.status = 'ATIVO'
        and private.atende_categoria(f.id, new.categoria)
    loop
      perform private.notificar(
        r.id, new.condominio_id, 'OCORRENCIA_ESPECIALIDADE',
        case when new.categoria = 'geral' then 'Nova ocorrência geral' else 'Nova ocorrência na sua especialidade' end,
        format('"%s" (%s) foi aberta e pode ser atendida por você.', new.titulo, categoria),
        'ocorrencia', new.id::text, 'normal', new.morador_id, autor);
    end loop;
  end if;

  return null;
end;
$function$;

-- 2. Aviso/evento fixado (só a gestão altera avisos: RLS atual) --------------------------------------
alter table public.avisos add column if not exists fixado_em timestamptz;
