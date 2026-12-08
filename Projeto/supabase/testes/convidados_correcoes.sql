-- Correções da revisão dos convidados (rodar com execute_sql). Tudo é desfeito no fim.
-- (1) morador cadastrado depois não vê liberações antigas do apartamento; (2) CPF com dígitos verificadores.
do $$
declare a1 uuid := gen_random_uuid(); a3 uuid := gen_random_uuid(); l1 bigint; n int;
begin
  insert into auth.users (id, aud, role, email) values
    (a1, 'authenticated', 'authenticated', 'convc.a1@exemplo.test'), (a3, 'authenticated', 'authenticated', 'convc.a3@exemplo.test');
  insert into public."Moradores" (id, nome, cpf, telefone, apartamento, bloco, condominio_id, status)
  values (a1, 'Conv Antigo', '000.000.012-44', '(61) 90000-0021', '1101', 'A', 4, 'ATIVO');

  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  l1 := public.criar_liberacao('[{"nome":"Ana Souza","cpf":"123.456.789-09"}]');
  begin perform public.criar_liberacao('[{"nome":"Ana","cpf":"123.456.789-00"}]'); raise exception 'FALHA: aceitou CPF com dígito errado';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;
  begin perform public.criar_liberacao('[{"nome":"Ana","cpf":"111.111.111-11"}]'); raise exception 'FALHA: aceitou CPF com números iguais';
  exception when others then if sqlerrm like 'FALHA%' then raise; end if; end;

  -- novo morador do mesmo apartamento, cadastrado depois
  perform set_config('role', 'postgres', true);
  insert into public."Moradores" (id, nome, cpf, telefone, apartamento, bloco, condominio_id, status, created_at)
  values (a3, 'Conv Novo', '000.000.013-25', '(61) 90000-0022', '1101', 'A', 4, 'ATIVO', now() + interval '1 minute');
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', a3)::text, true);
  select count(*) into n from public.liberacao_convidados where liberacao_id = l1;
  if n <> 0 then raise exception 'FALHA: morador novo vê lista antiga do apartamento'; end if;

  -- quem já morava continua vendo a própria
  perform set_config('request.jwt.claims', json_build_object('sub', a1)::text, true);
  select count(*) into n from public.liberacoes where id = l1;
  if n <> 1 then raise exception 'FALHA: morador não vê a própria liberação'; end if;

  raise exception 'OK';
end $$;
