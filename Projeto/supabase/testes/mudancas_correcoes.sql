-- Mudança de hoje com o horário já encerrado (rodar com execute_sql). Tudo é desfeito no fim.
-- Usa a janela 0h–0h01, que já passou em qualquer hora do dia (exceto no primeiro minuto).
do $$
declare v_sind uuid; a1 uuid := gen_random_uuid(); v_id bigint; v_msg text; n0 int; n1 int;
begin
  select sindico_id into v_sind from public."Gestao_Sindicos" where condominio_id = 4 and ativo;
  insert into auth.users (id, aud, role, email) values (a1, 'authenticated', 'authenticated', 'mud.hoje@exemplo.test');
  insert into public."Moradores" (id, nome, cpf, telefone, apartamento, bloco, condominio_id, status)
  values (a1, 'Mud Hoje', '000.000.006-04', '(61) 90000-0015', '1503', 'A', 4, 'ATIVO');
  delete from public.mudanca_config where condominio_id = 4;
  insert into public.mudanca_config (condominio_id, dias_semana, inicio, fim) values (4, '{0,1,2,3,4,5,6}', '00:00', '00:01');
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  n0 := (public.contadores_do_condominio(4) ->> 'mudancas_sem_aviso')::int;
  perform set_config('role', 'postgres', true);
  insert into public.mudancas (condominio_id, morador_id, bloco, apartamento, data) values (4, a1, 'A', '1503', private.hoje_br()) returning id into v_id;
  perform set_config('role', 'authenticated', true);
  n1 := (public.contadores_do_condominio(4) ->> 'mudancas_sem_aviso')::int;
  if n1 <> n0 then raise exception 'FALHA: mudança de hoje com horário encerrado conta como pendente'; end if;
  begin
    perform public.avisar_mudanca(v_id);
    raise exception 'FALHA: anunciou mudança cujo horário já terminou';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    v_msg := sqlerrm;
  end;
  if v_msg not like '%já terminou%' then raise exception 'FALHA: mensagem confusa: %', v_msg; end if;
  raise exception 'OK';
end $$;
