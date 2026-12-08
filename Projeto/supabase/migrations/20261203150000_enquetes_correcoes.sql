-- Correções da revisão das enquetes.
-- (1) Apartamento comparado sem diferença de maiúsculas/espaços (mesma regra de private.mora_na_unidade):
--     "b"/"101 " e "B"/"101" são o mesmo apartamento e votam uma vez só.
-- (2) O voto não guarda mais quem votou (só o apartamento, para o "um voto por apartamento").
-- (3) Enquete precisa de prazo de votação; depois de criada, a gestão não muda o tipo nem adia o prazo
--     (só pode antecipar, para encerrar a votação).

alter table public.enquete_votos drop column if exists morador_id;

alter table public.avisos drop constraint if exists avisos_enquete_prazo;
alter table public.avisos add constraint avisos_enquete_prazo check (tipo <> 'enquete' or votacao_ate is not null);

create or replace function private.tg_enquete_travar() returns trigger
language plpgsql set search_path = '' as $$
begin
  if old.tipo = 'enquete' or new.tipo = 'enquete' then
    new.tipo := old.tipo;
  end if;
  if old.votacao_ate is not null then
    new.votacao_ate := least(old.votacao_ate, coalesce(new.votacao_ate, old.votacao_ate));
  end if;
  return new;
end $$;
drop trigger if exists trg_enquete_travar on public.avisos;
create trigger trg_enquete_travar before update on public.avisos
for each row execute function private.tg_enquete_travar();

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
  select upper(btrim(coalesce(bloco, ''))) as bloco, upper(btrim(apartamento)) as apartamento into m
    from public."Moradores"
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

  insert into public.enquete_votos (aviso_id, opcao_id, condominio_id, bloco, apartamento)
  values (p_aviso, p_opcao, a.condominio_id, m.bloco, m.apartamento)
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
  select upper(btrim(coalesce(bloco, ''))) as bloco, upper(btrim(apartamento)) as apartamento into m
    from public."Moradores"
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
