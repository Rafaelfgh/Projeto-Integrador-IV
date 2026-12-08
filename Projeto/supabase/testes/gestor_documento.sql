-- CPF ou CNPJ do gestor de condomínios (rodar com execute_sql). Tudo é desfeito no fim.
do $$
declare
  v_master uuid; g1 uuid := gen_random_uuid(); g2 uuid := gen_random_uuid(); g3 uuid := gen_random_uuid();
  g4 uuid := gen_random_uuid(); g5 uuid := gen_random_uuid(); p jsonb;
begin
  select c.master_id into v_master from public."Condominios" c where c.status = 'ATIVO' and c.id = 4;

  -- grava só os números
  insert into auth.users (id, aud, role, email, raw_user_meta_data) values (g1, 'authenticated', 'authenticated', 'doc1@exemplo.test',
    '{"tipo":"sindico_profissional","nome":"Gestor Um","usuario":"gestor.doc1","telefone":"61900000005","tipo_documento":"CPF","documento":"123.456.789-09"}');
  if (select documento from public.sindicos_profissionais where id = g1) is distinct from '12345678909' then
    raise exception 'FALHA: CPF não gravado só com números';
  end if;

  -- CPF repetido: recusado
  begin
    insert into auth.users (id, aud, role, email, raw_user_meta_data) values (g2, 'authenticated', 'authenticated', 'doc2@exemplo.test',
      '{"tipo":"sindico_profissional","nome":"Gestor Dois","usuario":"gestor.doc2","telefone":"61900000006","tipo_documento":"CPF","documento":"12345678909"}');
    raise exception 'FALHA: aceitou CPF repetido';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
  end;

  -- mesmo CNPJ em dois gestores (mesma empresa): aceito
  insert into auth.users (id, aud, role, email, raw_user_meta_data) values (g3, 'authenticated', 'authenticated', 'doc3@exemplo.test',
    '{"tipo":"sindico_profissional","nome":"Gestor Tres","usuario":"gestor.doc3","telefone":"61900000007","tipo_documento":"CNPJ","documento":"11.222.333/0001-81"}');
  insert into auth.users (id, aud, role, email, raw_user_meta_data) values (g4, 'authenticated', 'authenticated', 'doc4@exemplo.test',
    '{"tipo":"sindico_profissional","nome":"Gestor Quatro","usuario":"gestor.doc4","telefone":"61900000008","tipo_documento":"CNPJ","documento":"11222333000181"}');

  -- sem documento (ou com tamanho errado): recusado
  begin
    insert into auth.users (id, aud, role, email, raw_user_meta_data) values (g5, 'authenticated', 'authenticated', 'doc5@exemplo.test',
      '{"tipo":"sindico_profissional","nome":"Gestor Cinco","usuario":"gestor.doc5","telefone":"61900000009","tipo_documento":"CPF","documento":"123"}');
    raise exception 'FALHA: aceitou cadastro sem CPF válido';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
  end;

  -- o Master vê o documento ao buscar pelo @
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_master)::text, true);
  p := public.buscar_sindico_profissional('gestor.doc3');
  if p ->> 'tipo_documento' is distinct from 'CNPJ' or p ->> 'documento' is distinct from '11222333000181' then
    raise exception 'FALHA: busca sem o documento = %', p;
  end if;

  -- o gestor não troca o próprio documento por gravação direta
  perform set_config('request.jwt.claims', json_build_object('sub', g1)::text, true);
  begin
    update public.sindicos_profissionais set documento = '98765432100' where id = g1;
    raise exception 'FALHA: gestor trocou o próprio CPF';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
  end;

  raise exception 'OK';
end $$;
