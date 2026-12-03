-- Categoria "Geral" e aviso fixado (rodar com execute_sql). Tudo é desfeito no fim.
do $$
declare
  v_func uuid; v_sind uuid; v_mor uuid; v_oc bigint; v_hid bigint; v_aviso bigint; nf int; n int; v_st text;
begin
  select sindico_id into v_sind from public."Gestao_Sindicos" where condominio_id = 4 and ativo;
  select id into v_mor from public."Moradores" where condominio_id = 4 and status = 'ATIVO' and id <> v_sind limit 1;
  select id into v_func from public."Funcionarios" where condominio_id = 4 and status = 'ATIVO' limit 1;
  select count(*) into nf from public."Funcionarios" where condominio_id = 4 and status = 'ATIVO';

  -- "Geral" existe; até a troca na main, fica fora da lista do site oficial (inativa)
  if not exists (select 1 from public.categorias_ocorrencia where slug = 'geral') then
    raise exception 'FALHA: categoria Geral não existe';
  end if;
  if exists (select 1 from public.categorias_ocorrencia where slug = 'geral' and ativo) then
    raise exception 'FALHA: Geral apareceu na lista do site oficial antes da troca';
  end if;

  -- funcionário sem especialidade nenhuma
  delete from public.funcionario_especialidades where funcionario_id = v_func;

  -- ocorrência Geral avisa todos os funcionários ativos
  insert into public."Ocorrencias" (titulo, descricao, categoria, privacidade, condominio_id, morador_id, status)
  values ('Teste geral', 'teste automatizado', 'geral', 'mural', 4, v_mor, 'Aberta') returning id into v_oc;
  select count(*) into n from public.notificacoes where tipo = 'OCORRENCIA_ESPECIALIDADE' and referencia_id = v_oc::text;
  if n <> nf then raise exception 'FALHA: Geral avisou % de % funcionários', n, nf; end if;

  insert into public."Ocorrencias" (titulo, descricao, categoria, privacidade, condominio_id, morador_id, status)
  values ('Teste hidraulica', 'teste automatizado', 'hidraulica', 'mural', 4, v_mor, 'Aberta') returning id into v_hid;

  -- qualquer funcionário atende a Geral: muda o status (pelas regras de acesso) e pede análise ao síndico
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_func)::text, true);
  perform public.mudar_status_ocorrencia(v_oc, 'Em Andamento', 'teste automatizado', '{}'::text[]);
  if (select status from public."Ocorrencias" where id = v_oc) <> 'Em Andamento' then
    raise exception 'FALHA: funcionário sem especialidade não mudou o status da Geral';
  end if;
  perform public.convocar_sindico(v_oc, 'teste');

  -- mas continua fora das outras categorias (sem a especialidade)
  begin
    perform public.mudar_status_ocorrencia(v_hid, 'Em Andamento', 'teste automatizado', '{}'::text[]);
  exception when others then null;
  end;
  perform set_config('role', 'postgres', true);
  select status into v_st from public."Ocorrencias" where id = v_hid;
  if v_st <> 'Aberta' then raise exception 'FALHA: funcionário sem especialidade mexeu em Hidráulica'; end if;

  -- aviso fixado: morador não fixa, gestão fixa
  perform set_config('role', 'postgres', true);
  insert into public.avisos (condominio_id, autor_id, autor_nome, tipo, titulo, conteudo, expira_em)
  values (4, v_sind, 'Síndico', 'aviso', 'Teste fixado', 'teste automatizado', now() + interval '1 day') returning id into v_aviso;
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_mor)::text, true);
  update public.avisos set fixado_em = now() where id = v_aviso;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FALHA: morador fixou aviso'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  update public.avisos set fixado_em = now() where id = v_aviso;
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'FALHA: síndico não conseguiu fixar'; end if;

  raise exception 'OK';
end $$;
