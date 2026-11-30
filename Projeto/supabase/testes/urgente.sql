-- Teste da ocorrência urgente (rodar com execute_sql). Tudo é desfeito no fim:
-- o bloco termina com raise exception 'OK' (sucesso) ou 'FALHA: ...' (o que quebrou).
do $$
declare
  v_sind uuid; v_func uuid; v_mor uuid; v_oc bigint; v_res bigint; v_urg boolean; v_nome text; n int; v_cond bigint := 4;
begin
  select morador_id into v_sind from public."Gestao_Sindicos" where condominio_id = v_cond and ativo;
  select id into v_func from public."Funcionarios" where condominio_id = v_cond and status = 'ATIVO' limit 1;
  select id into v_mor from public."Moradores" where condominio_id = v_cond and status = 'ATIVO' and id <> v_sind limit 1;
  if v_sind is null or v_func is null or v_mor is null then raise exception 'FALHA: faltam contas de teste no condomínio %', v_cond; end if;

  insert into public."Ocorrencias" (titulo, descricao, categoria, privacidade, condominio_id, morador_id, status)
  values ('Teste urgente', 'teste automatizado', 'manutencao', 'mural', v_cond, v_mor, 'Aberta') returning id into v_oc;
  insert into public."Ocorrencias" (titulo, descricao, categoria, privacidade, condominio_id, morador_id, status)
  values ('Teste resolvida', 'teste automatizado', 'manutencao', 'mural', v_cond, v_mor, 'Resolvida') returning id into v_res;

  perform set_config('role', 'authenticated', true);

  -- (a) síndico marca
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  perform public.marcar_urgente(v_oc, true);
  select urgente, urgente_por_nome into v_urg, v_nome from public."Ocorrencias" where id = v_oc;
  if not v_urg or v_nome is null then raise exception 'FALHA (a): síndico não marcou'; end if;

  -- (d2) mesmo o síndico não muda a coluna por update direto (só pela função)
  update public."Ocorrencias" set urgente = false where id = v_oc;
  select urgente into v_urg from public."Ocorrencias" where id = v_oc;
  if not v_urg then raise exception 'FALHA (d2): update direto mudou urgente'; end if;
  perform public.marcar_urgente(v_oc, false);

  -- (b) funcionário marca → aviso urgente aos gestores
  perform set_config('request.jwt.claims', json_build_object('sub', v_func)::text, true);
  perform public.marcar_urgente(v_oc, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  select count(*) into n from public.notificacoes
   where tipo = 'OCORRENCIA_URGENTE' and referencia_id = v_oc::text and prioridade = 'urgente';
  if n < 1 then raise exception 'FALHA (b): síndico não foi avisado'; end if;

  -- (c) morador não marca
  perform set_config('request.jwt.claims', json_build_object('sub', v_mor)::text, true);
  begin
    perform public.marcar_urgente(v_oc, false);
    raise exception 'FALHA (c): morador conseguiu marcar';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
  end;

  -- (e) ocorrência concluída não muda
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  begin
    perform public.marcar_urgente(v_res, true);
    raise exception 'FALHA (e): marcou ocorrência concluída';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
  end;

  raise exception 'OK';
end $$;
