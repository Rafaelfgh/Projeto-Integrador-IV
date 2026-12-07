-- Convidados liberados por 24 h (rodar com execute_sql). Tudo é desfeito no fim.
do $$
declare
  a1 uuid := gen_random_uuid(); b1 uuid := gen_random_uuid(); f1 uuid := gen_random_uuid(); f2 uuid := gen_random_uuid();
  l1 bigint; l2 bigint; n int; v_palavra text;
begin
  select palavra into v_palavra from private.palavras_bloqueadas limit 1;
  insert into auth.users (id, aud, role, email) values
    (a1, 'authenticated', 'authenticated', 'conv.a1@exemplo.test'), (b1, 'authenticated', 'authenticated', 'conv.b1@exemplo.test'),
    (f1, 'authenticated', 'authenticated', 'conv.f1@exemplo.test'), (f2, 'authenticated', 'authenticated', 'conv.f2@exemplo.test');
  -- cadastrados há dois dias (o teste volta a data de uma liberação para ontem)
  insert into public."Moradores" (id, nome, cpf, telefone, apartamento, bloco, condominio_id, status, created_at) values
    (a1, 'Conv A1', '000.000.010-82', '(61) 90000-0019', '1201', 'A', 4, 'ATIVO', now() - interval '2 days'),
    (b1, 'Conv B1', '000.000.011-63', '(61) 90000-0020', '1201', 'B', 4, 'ATIVO', now() - interval '2 days');
  insert into public."Funcionarios" (id, nome, condominio_id, status, porteiro) values
    (f1, 'Porteiro Teste', 4, 'ATIVO', true), (f2, 'Zelador Teste', 4, 'ATIVO', false);

  perform set_config('role', 'authenticated', true);

  -- morador cria a liberação (CPF gravado só com números)
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  l1 := public.criar_liberacao('[{"nome":"Ana Souza","cpf":"123.456.789-09"},{"nome":"Bruno Lima","cpf":"98765432100"}]');
  if (select expira_em - criada_em from public.liberacoes where id = l1) <> interval '24 hours' then
    raise exception 'FALHA: liberação não vale 24 horas';
  end if;
  if not exists (select 1 from public.liberacao_convidados where liberacao_id = l1 and cpf = '12345678909') then
    raise exception 'FALHA: CPF não gravado só com números';
  end if;
  -- listas inválidas
  begin perform public.criar_liberacao('[]'); raise exception 'FALHA: lista vazia';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;
  begin perform public.criar_liberacao('[{"nome":"Ana","cpf":"123"}]'); raise exception 'FALHA: CPF inválido';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;
  begin perform public.criar_liberacao('[{"nome":" ","cpf":"12345678909"}]'); raise exception 'FALHA: nome vazio';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;
  begin perform public.criar_liberacao(jsonb_build_array(jsonb_build_object('nome', 'Fulano ' || v_palavra, 'cpf', '12345678909')));
    raise exception 'FALHA: nome com palavrão';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;
  begin perform public.criar_liberacao((select jsonb_agg(jsonb_build_object('nome', 'Convidado ' || i, 'cpf', '12345678909')) from generate_series(1, 51) i));
    raise exception 'FALHA: aceitou 51 convidados';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;

  -- outro apartamento não vê nem mexe
  perform set_config('request.jwt.claims', json_build_object('sub', b1)::text, true);
  select count(*) into n from public.liberacoes where id = l1;
  if n <> 0 then raise exception 'FALHA: vizinho vê a liberação'; end if;
  select count(*) into n from public.liberacao_convidados where liberacao_id = l1;
  if n <> 0 then raise exception 'FALHA: vizinho vê os CPFs'; end if;
  begin perform public.adicionar_convidados(l1, '[{"nome":"Intruso","cpf":"11122233344"}]'); raise exception 'FALHA: vizinho adicionou';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;

  -- porteiro vê a liberação válida com os CPFs; funcionário que não é porteiro, não
  perform set_config('request.jwt.claims', json_build_object('sub', f1)::text, true);
  select count(*) into n from public.liberacao_convidados where liberacao_id = l1 and cpf is not null;
  if n <> 2 then raise exception 'FALHA: porteiro não vê a lista (%)', n; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', f2)::text, true);
  select count(*) into n from public.liberacoes where id = l1;
  if n <> 0 then raise exception 'FALHA: funcionário que não é porteiro vê liberação'; end if;

  -- morador adiciona e depois cancela: some da portaria
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  perform public.adicionar_convidados(l1, '[{"nome":"Carla Dias","cpf":"11144477735"}]');
  select count(*) into n from public.liberacao_convidados where liberacao_id = l1;
  if n <> 3 then raise exception 'FALHA: adicionar = %', n; end if;
  perform public.cancelar_liberacao(l1);
  perform set_config('request.jwt.claims', json_build_object('sub', f1)::text, true);
  select count(*) into n from public.liberacoes where id = l1;
  if n <> 0 then raise exception 'FALHA: porteiro vê liberação cancelada'; end if;

  -- vencida: some da portaria, não aceita convidados, o morador ainda vê a dele
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  l2 := public.criar_liberacao('[{"nome":"Davi Reis","cpf":"52998224725"}]');
  perform set_config('role', 'postgres', true);
  update public.liberacoes set criada_em = now() - interval '25 hours', expira_em = now() - interval '1 hour' where id = l2;
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', f1)::text, true);
  select count(*) into n from public.liberacoes where id = l2;
  if n <> 0 then raise exception 'FALHA: porteiro vê liberação vencida'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  begin perform public.adicionar_convidados(l2, '[{"nome":"Tarde","cpf":"52998224725"}]'); raise exception 'FALHA: adicionou em vencida';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;
  select count(*) into n from public.liberacoes where id = l2;
  if n <> 1 then raise exception 'FALHA: morador não vê a própria liberação vencida'; end if;

  -- 30 dias depois do vencimento os CPFs são apagados
  perform set_config('role', 'postgres', true);
  update public.liberacoes set expira_em = now() - interval '31 days' where id = l2;
  perform private.apagar_cpfs_convidados();
  if exists (select 1 from public.liberacao_convidados where liberacao_id = l2 and cpf is not null) then
    raise exception 'FALHA: CPF não foi apagado depois de 30 dias';
  end if;

  raise exception 'OK';
end $$;
