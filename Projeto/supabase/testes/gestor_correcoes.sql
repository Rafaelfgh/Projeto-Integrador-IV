-- Correções da revisão final (rodar com execute_sql). Tudo é desfeito no fim.
-- (1) síndico não grava direto em Funcionarios (só a Edge Function, com a chave do servidor)
-- (2) Master de condomínio PENDENTE não busca gestores pelo @
-- (3) o gestor enxerga a própria foto no Storage (necessário para trocar a foto com upsert)
do $$
declare
  v_sind uuid; v_vitima uuid := gen_random_uuid(); v_gestor uuid := gen_random_uuid(); v_pend uuid := gen_random_uuid();
  n int;
begin
  select sindico_id into v_sind from public."Gestao_Sindicos" where condominio_id = 4 and ativo;
  insert into auth.users (id, aud, role, email) values (v_vitima, 'authenticated', 'authenticated', 'vitima@exemplo.test');
  insert into auth.users (id, aud, role, email, raw_user_meta_data)
  values (v_gestor, 'authenticated', 'authenticated', 'gestor.foto@exemplo.test',
          '{"tipo":"sindico_profissional","nome":"Gestor Foto","usuario":"gestor.foto","telefone":"61900000003","tipo_documento":"CPF","documento":"90000000004"}');
  insert into auth.users (id, aud, role, email, raw_user_meta_data)
  values (v_pend, 'authenticated', 'authenticated', 'master.pendente@exemplo.test',
          '{"tipo":"master","nome":"Master Pendente","telefone":"61900000004","documento":"00000000000","condominio_nome":"Teste Pendente","endereco":"Rua Teste","cidade":"Brasília","estado":"DF","blocos":[{"nome":"A","andares":1,"aptos_por_andar":1}]}');
  insert into storage.objects (bucket_id, name, owner) values ('gestores', v_gestor::text || '/foto.jpg', v_gestor);

  perform set_config('role', 'authenticated', true);

  -- (1)
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  begin
    insert into public."Funcionarios" (id, condominio_id, nome, status) values (v_vitima, 4, 'Invasor', 'ATIVO');
    raise exception 'FALHA (1): síndico gravou direto em Funcionarios';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
  end;

  -- (2)
  perform set_config('request.jwt.claims', json_build_object('sub', v_pend)::text, true);
  begin
    perform public.buscar_sindico_profissional('gestor.foto');
    raise exception 'FALHA (2): Master de condomínio pendente buscou gestor';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
  end;

  -- (3)
  perform set_config('request.jwt.claims', json_build_object('sub', v_gestor)::text, true);
  select count(*) into n from storage.objects where bucket_id = 'gestores' and name = v_gestor::text || '/foto.jpg';
  if n <> 1 then raise exception 'FALHA (3): gestor não enxerga a própria foto (trocar a foto falharia)'; end if;

  -- (4) depois de limitar o que o gestor altera (só foto e telefone), a foto continua gravando
  update public.sindicos_profissionais set foto = 'https://exemplo.test/f.jpg' where id = v_gestor;
  if (select foto from public.sindicos_profissionais where id = v_gestor) is distinct from 'https://exemplo.test/f.jpg' then
    raise exception 'FALHA (4): gestor não consegue mais gravar a própria foto';
  end if;

  raise exception 'OK';
end $$;
