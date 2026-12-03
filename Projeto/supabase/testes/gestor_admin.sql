-- Teste da administração do gestor (rodar com execute_sql). Tudo é desfeito no fim.
do $$
declare
  v_cond bigint; v_master uuid; v_gestor uuid := gen_random_uuid(); v_sind4 uuid; v_mor4 uuid;
  p jsonb; c jsonb; n int; v_oc bigint;
begin
  select c.id, c.master_id into v_cond, v_master from public."Condominios" c
   where c.status = 'ATIVO' and c.id <> 4
     and not exists (select 1 from public."Gestao_Sindicos" g where g.condominio_id = c.id and g.ativo)
   limit 1;
  select morador_id into v_sind4 from public."Gestao_Sindicos" where condominio_id = 4 and ativo;
  select id into v_mor4 from public."Moradores" where condominio_id = 4 and status = 'ATIVO' and id <> v_sind4 limit 1;
  if v_cond is null then raise exception 'FALHA: precisa de um condomínio ATIVO sem síndico'; end if;

  insert into auth.users (id, aud, role, email, raw_user_meta_data)
  values (v_gestor, 'authenticated', 'authenticated', 'gestor.admin@exemplo.test',
          '{"tipo":"sindico_profissional","nome":"Gestor Admin","usuario":"gestor.admin","telefone":"61900000002","tipo_documento":"CPF","documento":"90000000003"}');
  insert into public."Ocorrencias" (titulo, descricao, categoria, privacidade, condominio_id, morador_id, status, urgente)
  values ('Teste contagem urgente', 'teste automatizado', 'manutencao', 'mural', 4, v_mor4, 'Aberta', true) returning id into v_oc;

  perform set_config('role', 'authenticated', true);

  -- Master acha o gestor pelo @ (com maiúscula, espaço e @ na frente)
  perform set_config('request.jwt.claims', json_build_object('sub', v_master)::text, true);
  p := public.buscar_sindico_profissional(' @Gestor.Admin ');
  if p ->> 'usuario' is distinct from 'gestor.admin' or p ->> 'nome' is distinct from 'Gestor Admin' then
    raise exception 'FALHA: busca pelo @ = %', p;
  end if;
  if public.buscar_sindico_profissional('ninguem.aqui') is not null then raise exception 'FALHA: busca inventou gestor'; end if;

  -- Nomeia; nomear de novo com síndico ativo é recusado
  perform public.nomear_sindico(v_cond, null, 'gestor.admin');
  begin
    perform public.nomear_sindico(v_cond, null, 'gestor.admin');
    raise exception 'FALHA: nomeou com síndico ativo';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    if sqlerrm not like '%já tem síndico%' then raise exception 'FALHA: mensagem errada: %', sqlerrm; end if;
  end;

  -- Gestor: central com o condomínio dele; não lê contadores de outro condomínio
  perform set_config('request.jwt.claims', json_build_object('sub', v_gestor)::text, true);
  c := public.central_do_gestor();
  if jsonb_array_length(c) <> 1 or (c -> 0 ->> 'id')::bigint <> v_cond or not (c -> 0 ? 'urgentes') then
    raise exception 'FALHA: central = %', c;
  end if;
  begin
    perform public.contadores_do_condominio(4);
    raise exception 'FALHA: gestor leu contadores do condomínio 4';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
  end;

  -- Síndico agora cria bloco; morador não
  insert into public.blocos (condominio_id, nome, andares, aptos_por_andar) values (v_cond, 'Z', 1, 1);
  perform set_config('request.jwt.claims', json_build_object('sub', v_mor4)::text, true);
  begin
    insert into public.blocos (condominio_id, nome, andares, aptos_por_andar) values (4, 'Z', 1, 1);
    raise exception 'FALHA: morador criou bloco';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
  end;

  -- Contadores do condomínio contam a urgente
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind4)::text, true);
  if (public.contadores_do_condominio(4) ->> 'urgentes')::int < 1 then raise exception 'FALHA: urgentes não contadas'; end if;

  -- Master revoga
  perform set_config('request.jwt.claims', json_build_object('sub', v_master)::text, true);
  perform public.revogar_sindico(v_cond);
  perform set_config('role', 'postgres', true);
  select count(*) into n from public."Gestao_Sindicos" where condominio_id = v_cond and ativo;
  if n <> 0 then raise exception 'FALHA: revogar não tirou o síndico'; end if;

  raise exception 'OK';
end $$;
