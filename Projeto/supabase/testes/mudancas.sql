-- Agendamento de mudança (rodar com execute_sql). Tudo é desfeito no fim.
do $$
declare
  v_sind uuid; a1 uuid := gen_random_uuid(); a2 uuid := gen_random_uuid(); b1 uuid := gen_random_uuid();
  d date; d2 date; domingo date; m_a1 bigint; m_b1 bigint; v_aviso bigint; n int; r jsonb; v_txt text;
begin
  select sindico_id into v_sind from public."Gestao_Sindicos" where condominio_id = 4 and ativo;
  -- próximo dia útil (seg–sáb) a partir de amanhã, o seguinte, e o próximo domingo
  d := private.hoje_br() + 1;
  while extract(dow from d) = 0 loop d := d + 1; end loop;
  d2 := d + 1;
  while extract(dow from d2) = 0 loop d2 := d2 + 1; end loop;
  domingo := private.hoje_br() + 1;
  while extract(dow from domingo) <> 0 loop domingo := domingo + 1; end loop;

  insert into auth.users (id, aud, role, email) values
    (a1, 'authenticated', 'authenticated', 'mud.a1@exemplo.test'),
    (a2, 'authenticated', 'authenticated', 'mud.a2@exemplo.test'),
    (b1, 'authenticated', 'authenticated', 'mud.b1@exemplo.test');
  insert into public."Moradores" (id, nome, cpf, telefone, apartamento, bloco, condominio_id, status) values
    (a1, 'Mud A1', '000.000.003-53', '(61) 90000-0012', '1501', 'A', 4, 'ATIVO'),
    (a2, 'Mud A2', '000.000.004-34', '(61) 90000-0013', '1502', 'a ', 4, 'ATIVO'),
    (b1, 'Mud B1', '000.000.005-15', '(61) 90000-0014', '1501', 'B', 4, 'ATIVO');

  perform set_config('role', 'authenticated', true);

  -- sem configuração: não agenda
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  begin
    perform public.agendar_mudanca(d);
    raise exception 'FALHA: agendou sem configuração';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if;
  end;

  -- morador não configura; síndico configura (seg–sáb, 8h às 17h)
  begin
    insert into public.mudanca_config (condominio_id, dias_semana, inicio, fim) values (4, '{1,2,3,4,5,6}', '08:00', '17:00');
    raise exception 'FALHA: morador configurou';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if;
  end;
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  delete from public.mudanca_config where condominio_id = 4;
  insert into public.mudanca_config (condominio_id, dias_semana, inicio, fim) values (4, '{1,2,3,4,5,6}', '08:00', '17:00');

  -- A1 agenda; síndico é avisado
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  m_a1 := public.agendar_mudanca(d);
  perform set_config('role', 'postgres', true);
  select count(*) into n from public.notificacoes where tipo = 'MUDANCA_AGENDADA' and referencia_id = m_a1::text;
  if n = 0 then raise exception 'FALHA: síndico não foi avisado do agendamento'; end if;
  perform set_config('role', 'authenticated', true);

  -- A1 não agenda outra enquanto tem uma
  begin
    perform public.agendar_mudanca(d2);
    raise exception 'FALHA: apartamento agendou duas mudanças';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if;
  end;

  -- A2 (mesmo bloco, escrito "a "): o dia está ocupado, mas não vê de quem
  perform set_config('request.jwt.claims', json_build_object('sub', a2)::text, true);
  if not exists (select 1 from public.dias_ocupados_mudanca(d, d + 5) x where x = d) then
    raise exception 'FALHA: dia ocupado não aparece para o mesmo bloco';
  end if;
  select count(*) into n from public.mudancas;
  if n <> 0 then raise exception 'FALHA: morador vê mudança do vizinho'; end if;
  begin
    perform public.agendar_mudanca(d);
    raise exception 'FALHA: mesmo bloco agendou o mesmo dia';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if;
  end;
  -- dias fora da regra
  begin perform public.agendar_mudanca(domingo); raise exception 'FALHA: agendou no domingo';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;
  begin perform public.agendar_mudanca(private.hoje_br()); raise exception 'FALHA: agendou para hoje';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;
  begin perform public.agendar_mudanca(private.hoje_br() + 61); raise exception 'FALHA: agendou depois de 60 dias';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;
  -- não cancela a mudança do vizinho
  begin perform public.cancelar_mudanca(m_a1); raise exception 'FALHA: cancelou mudança de outro apartamento';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;

  -- B1 (outro bloco) agenda o mesmo dia
  perform set_config('request.jwt.claims', json_build_object('sub', b1)::text, true);
  m_b1 := public.agendar_mudanca(d);

  -- síndico anuncia a de A1 (sem o apartamento), não anuncia duas vezes; B1 conta como "sem aviso"
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  v_aviso := public.avisar_mudanca(m_a1);
  select titulo || ' ' || conteudo into v_txt from public.avisos where id = v_aviso;
  if v_txt not like '%Bloco A%' or v_txt like '%1501%' then raise exception 'FALHA: texto do aviso = %', v_txt; end if;
  begin perform public.avisar_mudanca(m_a1); raise exception 'FALHA: anunciou duas vezes';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;
  if (public.contadores_do_condominio(4) ->> 'mudancas_sem_aviso')::int < 1 then
    raise exception 'FALHA: contador de mudanças sem aviso';
  end if;

  -- A1 cancela: aviso sai do mural, síndico é avisado, o dia fica livre para A2
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  perform public.cancelar_mudanca(m_a1);
  perform set_config('role', 'postgres', true);
  if (select expira_em from public.avisos where id = v_aviso) > now() then
    raise exception 'FALHA: aviso continua no mural depois do cancelamento';
  end if;
  select count(*) into n from public.notificacoes where tipo = 'MUDANCA_CANCELADA' and referencia_id = m_a1::text;
  if n = 0 then raise exception 'FALHA: síndico não foi avisado do cancelamento'; end if;
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  begin perform public.avisar_mudanca(m_a1); raise exception 'FALHA: anunciou mudança cancelada';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;
  perform set_config('request.jwt.claims', json_build_object('sub', a2)::text, true);
  perform public.agendar_mudanca(d);

  raise exception 'OK';
end $$;
