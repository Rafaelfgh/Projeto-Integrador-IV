-- Enquetes (rodar com execute_sql). Tudo é desfeito no fim.
do $$
declare
  v_sind uuid; v_master uuid; v_func uuid; m1 uuid; m2 uuid := gen_random_uuid(); m1_bloco text; m1_apto text;
  v_enq bigint; v_outra bigint; o1 bigint; o2 bigint; o_outra bigint; r jsonb; n int; v_palavra text;
begin
  select sindico_id into v_sind from public."Gestao_Sindicos" where condominio_id = 4 and ativo;
  select master_id into v_master from public."Condominios" where id = 4;
  select palavra into v_palavra from private.palavras_bloqueadas limit 1;  -- lida antes de trocar de papel
  select id into v_func from public."Funcionarios" where condominio_id = 4 and status = 'ATIVO' limit 1;
  select id, bloco, apartamento into m1, m1_bloco, m1_apto from public."Moradores"
   where condominio_id = 4 and status = 'ATIVO' and id <> v_sind limit 1;
  -- segundo morador no mesmo apartamento
  insert into auth.users (id, aud, role, email) values (m2, 'authenticated', 'authenticated', 'm2.enquete@exemplo.test');
  insert into public."Moradores" (id, nome, cpf, telefone, apartamento, bloco, condominio_id, status)
  values (m2, 'Morador Dois', '000.000.001-91', '(61) 90000-0010', m1_apto, m1_bloco, 4, 'ATIVO');

  perform set_config('role', 'authenticated', true);

  -- morador não cria enquete
  perform set_config('request.jwt.claims', json_build_object('sub', m1)::text, true);
  begin
    perform public.criar_enquete(4, 'Pergunta', '', array['A', 'B'], now() + interval '2 days');
    raise exception 'FALHA: morador criou enquete';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if;
  end;

  -- síndico cria; opções inválidas são recusadas
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  begin
    perform public.criar_enquete(4, 'Pergunta', '', array['Só uma'], now() + interval '2 days');
    raise exception 'FALHA: aceitou 1 opção';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if;
  end;
  begin
    perform public.criar_enquete(4, 'Pergunta', '', array['A', ' a '], now() + interval '2 days');
    raise exception 'FALHA: aceitou opção repetida';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if;
  end;
  begin  -- opção com palavra bloqueada (pega a palavra da própria lista do banco)
    perform public.criar_enquete(4, 'Pergunta limpa', '',
      array['Opção boa', 'Opção ' || v_palavra], now() + interval '2 days');
    raise exception 'FALHA: aceitou palavrão na opção';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if;
  end;
  v_enq := public.criar_enquete(4, 'Qual o melhor dia?', '', array['Sábado', 'Domingo'], now() + interval '2 days');
  v_outra := public.criar_enquete(4, 'Outra', 'x', array['X', 'Y'], now() + interval '2 days');
  select id into o1 from public.enquete_opcoes where aviso_id = v_enq and texto = 'Sábado';
  select id into o2 from public.enquete_opcoes where aviso_id = v_enq and texto = 'Domingo';
  select id into o_outra from public.enquete_opcoes where aviso_id = v_outra limit 1;
  if (select expira_em - votacao_ate from public.avisos where id = v_enq) <> interval '7 days' then
    raise exception 'FALHA: enquete não fica 7 dias depois da votação';
  end if;

  -- morador: antes de votar não vê porcentagem
  perform set_config('request.jwt.claims', json_build_object('sub', m1)::text, true);
  r := public.resultado_enquete(v_enq);
  if (r ->> 'pode_votar')::boolean is not true or (r ->> 'mostra_resultado')::boolean then
    raise exception 'FALHA: antes de votar = %', r;
  end if;
  -- opção de outra enquete: recusado
  begin
    perform public.votar_enquete(v_enq, o_outra);
    raise exception 'FALHA: votou com opção de outra enquete';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if;
  end;
  perform public.votar_enquete(v_enq, o1);

  -- o outro morador do apartamento: já votou, vê o voto do apartamento e o resultado
  perform set_config('request.jwt.claims', json_build_object('sub', m2)::text, true);
  begin
    perform public.votar_enquete(v_enq, o2);
    raise exception 'FALHA: apartamento votou duas vezes';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if;
  end;
  r := public.resultado_enquete(v_enq);
  if (r ->> 'voto_do_apartamento')::bigint <> o1 or (r ->> 'mostra_resultado')::boolean is not true
     or (r ->> 'total')::int <> 1 then
    raise exception 'FALHA: depois do voto do apartamento = %', r;
  end if;

  -- funcionário e gestão não votam; ninguém lê a tabela de votos
  perform set_config('request.jwt.claims', json_build_object('sub', v_func)::text, true);
  begin
    perform public.votar_enquete(v_enq, o2);
    raise exception 'FALHA: funcionário votou';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if;
  end;
  perform set_config('request.jwt.claims', json_build_object('sub', v_master)::text, true);
  begin  -- sem permissão nenhuma na tabela de votos (voto secreto)
    select count(*) into n from public.enquete_votos;
    if n <> 0 then raise exception 'FALHA: Master leu a tabela de votos'; end if;
  exception when insufficient_privilege then null;
  end;
  r := public.resultado_enquete(v_enq);
  if (r ->> 'mostra_resultado')::boolean is not true then raise exception 'FALHA: gestão não vê a contagem'; end if;

  -- depois do prazo: ninguém vota
  perform set_config('role', 'postgres', true);
  update public.avisos set votacao_ate = now() - interval '1 minute' where id = v_enq;
  delete from public.enquete_votos where aviso_id = v_enq;
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', m2)::text, true);
  begin
    perform public.votar_enquete(v_enq, o2);
    raise exception 'FALHA: votou depois do prazo';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if;
  end;

  raise exception 'OK';
end $$;
