-- Mudança: alterar o dia, revogar (síndico) e reagendar/cancelar depois de revogada (rodar com execute_sql).
-- Tudo é desfeito no fim.
do $$
declare
  v_sind uuid; a1 uuid := gen_random_uuid(); a2 uuid := gen_random_uuid();
  d date; d2 date; d3 date; m1 bigint; m2 bigint; m3 bigint; v1 bigint; v2 bigint; v3 bigint; n int; x record;
begin
  select sindico_id into v_sind from public."Gestao_Sindicos" where condominio_id = 4 and ativo;
  d := private.hoje_br() + 1; d2 := d + 1; d3 := d + 2;
  insert into auth.users (id, aud, role, email) values
    (a1, 'authenticated', 'authenticated', 'rev.a1@exemplo.test'), (a2, 'authenticated', 'authenticated', 'rev.a2@exemplo.test');
  insert into public."Moradores" (id, nome, cpf, telefone, apartamento, bloco, condominio_id, status) values
    (a1, 'Rev A1', '000.000.007-87', '(61) 90000-0016', '1504', 'A', 4, 'ATIVO'),
    (a2, 'Rev A2', '000.000.008-68', '(61) 90000-0017', '1404', 'A', 4, 'ATIVO');
  delete from public.mudanca_config where condominio_id = 4;
  insert into public.mudanca_config (condominio_id, dias_semana, inicio, fim) values (4, '{0,1,2,3,4,5,6}', '08:00', '17:00');

  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  m1 := public.agendar_mudanca(d);
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  v1 := public.avisar_mudanca(m1);

  -- vizinho não altera
  perform set_config('request.jwt.claims', json_build_object('sub', a2)::text, true);
  begin perform public.alterar_mudanca(m1, d3); raise exception 'FALHA: vizinho alterou';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;

  -- morador altera o dia: aviso é excluído e volta a "não avisado"; síndico é avisado
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  perform public.alterar_mudanca(m1, d2);
  perform set_config('role', 'postgres', true);
  select * into x from public.mudancas where id = m1;
  if x.data <> d2 or x.aviso_id is not null then raise exception 'FALHA: alterar = %', row_to_json(x); end if;
  if exists (select 1 from public.avisos where id = v1) then raise exception 'FALHA: aviso não foi excluído ao alterar'; end if;
  if not exists (select 1 from public.notificacoes where tipo = 'MUDANCA_ALTERADA' and referencia_id = m1::text) then
    raise exception 'FALHA: síndico não foi avisado da alteração';
  end if;
  perform set_config('role', 'authenticated', true);

  -- revogar: só a gestão, com justificativa; aviso excluído; morador avisado; dia liberado
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  v2 := public.avisar_mudanca(m1);
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  begin perform public.revogar_mudanca(m1, 'quero'); raise exception 'FALHA: morador revogou';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  begin perform public.revogar_mudanca(m1, '  '); raise exception 'FALHA: revogou sem justificativa';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;
  perform public.revogar_mudanca(m1, 'Elevador de serviço em manutenção neste dia.');
  perform set_config('role', 'postgres', true);
  select * into x from public.mudancas where id = m1;
  if x.status <> 'revogada' or x.motivo_revogacao is null or x.aviso_id is not null then raise exception 'FALHA: revogar = %', row_to_json(x); end if;
  if exists (select 1 from public.avisos where id = v2) then raise exception 'FALHA: aviso não foi excluído ao revogar'; end if;
  if not exists (select 1 from public.notificacoes where tipo = 'MUDANCA_REVOGADA' and destinatario_id = a1) then
    raise exception 'FALHA: morador não foi avisado da revogação';
  end if;
  perform set_config('role', 'authenticated', true);

  -- o dia ficou livre: o vizinho agenda
  perform set_config('request.jwt.claims', json_build_object('sub', a2)::text, true);
  m2 := public.agendar_mudanca(d2);

  -- o morador revogado vê o motivo e reagenda (a revogada fica resolvida)
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  select * into x from public.mudancas where id = m1;
  if x.motivo_revogacao is null then raise exception 'FALHA: morador não vê o motivo'; end if;
  m3 := public.agendar_mudanca(d3);
  perform set_config('role', 'postgres', true);
  if (select dispensada_em from public.mudancas where id = m1) is null then raise exception 'FALHA: revogada não foi resolvida ao reagendar'; end if;
  perform set_config('role', 'authenticated', true);

  -- cancelar uma mudança anunciada exclui o aviso
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  v3 := public.avisar_mudanca(m3);
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  perform public.cancelar_mudanca(m3);
  perform set_config('role', 'postgres', true);
  if exists (select 1 from public.avisos where id = v3) then raise exception 'FALHA: aviso não foi excluído ao cancelar'; end if;
  perform set_config('role', 'authenticated', true);

  -- revogada → o morador escolhe "cancelar": fica resolvida, sem voltar a agendada
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  perform public.revogar_mudanca(m2, 'Obra no hall.');
  perform set_config('request.jwt.claims', json_build_object('sub', a2)::text, true);
  perform public.cancelar_mudanca(m2);
  perform set_config('role', 'postgres', true);
  select * into x from public.mudancas where id = m2;
  if x.status <> 'revogada' or x.dispensada_em is null then raise exception 'FALHA: cancelar revogada = %', row_to_json(x); end if;

  raise exception 'OK';
end $$;
