-- Aviso de mudança excluído leva junto as notificações "Novo aviso"; revogar depois do horário é recusado.
-- (rodar com execute_sql; tudo é desfeito no fim)
do $$
declare v_sind uuid; a1 uuid := gen_random_uuid(); m1 bigint; m2 bigint; v1 bigint; v_msg text;
begin
  select sindico_id into v_sind from public."Gestao_Sindicos" where condominio_id = 4 and ativo;
  insert into auth.users (id, aud, role, email) values (a1, 'authenticated', 'authenticated', 'avap.a1@exemplo.test');
  insert into public."Moradores" (id, nome, cpf, telefone, apartamento, bloco, condominio_id, status)
  values (a1, 'Avap A1', '000.000.009-49', '(61) 90000-0018', '1304', 'A', 4, 'ATIVO');
  delete from public.mudanca_config where condominio_id = 4;
  insert into public.mudanca_config (condominio_id, dias_semana, inicio, fim) values (4, '{0,1,2,3,4,5,6}', '08:00', '17:00');

  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  m1 := public.agendar_mudanca(private.hoje_br() + 1);
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  v1 := public.avisar_mudanca(m1);
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  perform public.alterar_mudanca(m1, private.hoje_br() + 2);
  perform set_config('role', 'postgres', true);
  if exists (select 1 from public.notificacoes where referencia_tipo = 'aviso' and referencia_id = v1::text) then
    raise exception 'FALHA: notificações do aviso excluído continuam no sino';
  end if;

  -- mudança de hoje com o horário encerrado (janela 0h–0h01): revogar é recusado
  update public.mudanca_config set inicio = '00:00', fim = '00:01' where condominio_id = 4;
  insert into public.mudancas (condominio_id, morador_id, bloco, apartamento, data)
  values (4, a1, 'B', '1301', private.hoje_br()) returning id into m2;
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  begin
    perform public.revogar_mudanca(m2, 'Teste de revogação tardia.');
    raise exception 'FALHA: revogou mudança cujo horário já terminou';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    v_msg := sqlerrm;
  end;
  if v_msg not like '%já terminou%' then raise exception 'FALHA: mensagem = %', v_msg; end if;

  raise exception 'OK';
end $$;
