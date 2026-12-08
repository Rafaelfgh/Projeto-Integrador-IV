-- Correções da revisão das enquetes (rodar com execute_sql). Tudo é desfeito no fim.
do $$
declare
  v_sind uuid; m1 uuid; m3 uuid := gen_random_uuid(); m_outro uuid; m1_bloco text; m1_apto text;
  v_enq bigint; o1 bigint; o2 bigint; r jsonb; n int; v_tipo text;
begin
  select sindico_id into v_sind from public."Gestao_Sindicos" where condominio_id = 4 and ativo;
  select id, bloco, apartamento into m1, m1_bloco, m1_apto from public."Moradores"
   where condominio_id = 4 and status = 'ATIVO' and id <> v_sind limit 1;
  select id into m_outro from public."Moradores"
   where condominio_id = 4 and status = 'ATIVO' and id not in (v_sind, m1)
     and (upper(btrim(bloco)), upper(btrim(apartamento))) <> (upper(btrim(m1_bloco)), upper(btrim(m1_apto))) limit 1;
  -- mesmo apartamento de m1, escrito diferente (minúscula e espaço)
  insert into auth.users (id, aud, role, email) values (m3, 'authenticated', 'authenticated', 'm3.enquete@exemplo.test');
  insert into public."Moradores" (id, nome, cpf, telefone, apartamento, bloco, condominio_id, status)
  values (m3, 'Morador Tres', '000.000.002-72', '(61) 90000-0011', m1_apto || ' ', lower(m1_bloco), 4, 'ATIVO');

  -- (a) "Votação até" é obrigatória numa enquete
  begin
    insert into public.avisos (condominio_id, autor_id, autor_nome, tipo, titulo, conteudo, expira_em)
    values (4, v_sind, 'x', 'enquete', 'Sem prazo', 'x', now() + interval '1 day');
    raise exception 'FALHA (a): enquete sem prazo de votação';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if;
  end;

  -- (b) o voto não guarda quem votou
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'enquete_votos' and column_name = 'morador_id') then
    raise exception 'FALHA (b): voto ainda guarda o morador';
  end if;

  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  v_enq := public.criar_enquete(4, 'Pergunta', '', array['Sim', 'Não'], now() + interval '2 days');
  select id into o1 from public.enquete_opcoes where aviso_id = v_enq and texto = 'Sim';
  select id into o2 from public.enquete_opcoes where aviso_id = v_enq and texto = 'Não';

  -- (f) explicação vazia não vira cópia da pergunta
  if (select conteudo from public.avisos where id = v_enq) <> '' then
    raise exception 'FALHA (f): explicação vazia virou texto';
  end if;

  -- (c) gestão não muda o tipo nem adia o prazo depois de criada
  update public.avisos set tipo = 'aviso' where id = v_enq;
  select tipo into v_tipo from public.avisos where id = v_enq;
  if v_tipo <> 'enquete' then raise exception 'FALHA (c): enquete virou %', v_tipo; end if;
  begin
    update public.avisos set votacao_ate = now() + interval '30 days' where id = v_enq;
  exception when others then null;
  end;
  if (select votacao_ate from public.avisos where id = v_enq) > now() + interval '3 days' then
    raise exception 'FALHA (c): prazo da votação foi adiado';
  end if;

  -- (d) mesmo apartamento escrito diferente = um voto só
  perform set_config('request.jwt.claims', json_build_object('sub', m1)::text, true);
  perform public.votar_enquete(v_enq, o1);
  perform set_config('request.jwt.claims', json_build_object('sub', m3)::text, true);
  r := public.resultado_enquete(v_enq);
  if (r ->> 'voto_do_apartamento')::bigint is distinct from o1 or (r ->> 'pode_votar')::boolean then
    raise exception 'FALHA (d): apartamento escrito diferente parece outro = %', r;
  end if;
  begin
    perform public.votar_enquete(v_enq, o2);
    raise exception 'FALHA (d): apartamento votou duas vezes';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if;
  end;

  -- (e) encerrar a votação (antecipar o prazo) é permitido; depois disso todos veem o resultado
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  update public.avisos set votacao_ate = now() - interval '1 second', expira_em = now() + interval '7 days' where id = v_enq;
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'FALHA (e): gestão não conseguiu encerrar a votação'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', m_outro)::text, true);
  r := public.resultado_enquete(v_enq);
  if (r ->> 'mostra_resultado')::boolean is not true or (r ->> 'pode_votar')::boolean then
    raise exception 'FALHA (e): depois de fechar, outro apartamento = %', r;
  end if;

  raise exception 'OK';
end $$;
