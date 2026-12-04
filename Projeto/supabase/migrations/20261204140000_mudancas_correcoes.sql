-- Correções da revisão do agendamento de mudança.
-- (1) Cancelar e anunciar travam a linha da mudança: um não cruza com o outro (sem aviso órfão no mural).
-- (2) Mudança de hoje cujo horário já terminou: não dá para anunciar (mensagem clara) e não conta na bolinha.

create or replace function private.mudanca_encerrada(p_data date, p_fim time) returns boolean
language sql stable set search_path = '' as $$
  select p_data < private.hoje_br()
      or (p_data = private.hoje_br() and (now() at time zone 'America/Sao_Paulo')::time >= p_fim);
$$;

create or replace function public.cancelar_mudanca(p_id bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare
  x record;
  u record;
  d uuid;
begin
  select * into x from public.mudancas where id = p_id for update;  -- trava: cancelar e anunciar não se cruzam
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

create or replace function public.avisar_mudanca(p_id bigint) returns bigint
language plpgsql security definer set search_path = '' as $$
declare
  x       record;
  c       record;
  v_aviso bigint;
  v_txt   text;
begin
  select * into x from public.mudancas where id = p_id for update;  -- trava: cancelar e anunciar não se cruzam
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
  if c.condominio_id is not null and private.mudanca_encerrada(x.data, c.fim) then
    raise exception 'O horário desta mudança já terminou.' using errcode = '23514', hint = 'encerrada';
  end if;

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
    'mudancas_sem_aviso', (select count(*) from public.mudancas m
                             left join public.mudanca_config c on c.condominio_id = m.condominio_id
                            where m.condominio_id = p_condominio and m.status = 'agendada' and m.aviso_id is null
                              and m.data >= private.hoje_br()
                              and not private.mudanca_encerrada(m.data, coalesce(c.fim, time '23:59:59')))
  );
end $$;
