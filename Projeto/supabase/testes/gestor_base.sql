-- Teste da base do Gestor de condomínios (rodar com execute_sql). Tudo é desfeito no fim:
-- termina com raise exception 'OK' (sucesso) ou 'FALHA: ...'.
do $$
declare
  v_sind uuid; v_mor uuid; v_gestor uuid := gen_random_uuid(); v_sem uuid := gen_random_uuid();
  v_cond_gestor bigint; v_id bigint; v_sid uuid; n int; p jsonb;
begin
  select morador_id into v_sind from public."Gestao_Sindicos" where condominio_id = 4 and ativo;
  select id into v_mor from public."Moradores" where condominio_id = 4 and status = 'ATIVO' and id <> v_sind limit 1;
  select c.id into v_cond_gestor from public."Condominios" c
   where c.status = 'ATIVO' and c.id <> 4
     and not exists (select 1 from public."Gestao_Sindicos" g where g.condominio_id = c.id and g.ativo)
   limit 1;
  if v_cond_gestor is null then raise exception 'FALHA: precisa de um condomínio ATIVO sem síndico'; end if;

  -- (a) o site atual grava só morador_id: sindico_id é preenchido sozinho
  insert into public."Gestao_Sindicos" (condominio_id, morador_id, ativo) values (4, v_mor, false) returning id, sindico_id into v_id, v_sid;
  if v_sid is distinct from v_mor then raise exception 'FALHA (a): sindico_id não foi preenchido'; end if;

  -- (c) cadastro de gestor cria o perfil
  insert into auth.users (id, aud, role, email, raw_user_meta_data)
  values (v_gestor, 'authenticated', 'authenticated', 'gestor.teste@exemplo.test',
          '{"tipo":"sindico_profissional","nome":"Gestor Teste","usuario":"Gestor.Teste","telefone":"61900000000","tipo_documento":"CPF","documento":"90000000001"}');
  insert into auth.users (id, aud, role, email, raw_user_meta_data)
  values (v_sem, 'authenticated', 'authenticated', 'gestor.sem@exemplo.test',
          '{"tipo":"sindico_profissional","nome":"Gestor Sem","usuario":"gestor.sem","telefone":"61900000001","tipo_documento":"CPF","documento":"90000000002"}');
  select count(*) into n from public.sindicos_profissionais where id = v_gestor and usuario = 'gestor.teste';
  if n <> 1 then raise exception 'FALHA (c): perfil do gestor não foi criado (ou @ não normalizado)'; end if;

  insert into public."Gestao_Sindicos" (condominio_id, sindico_id, tipo, ativo) values (v_cond_gestor, v_gestor, 'profissional', true);
  if private.nome_usuario(v_gestor) is distinct from 'Gestor Teste' then raise exception 'FALHA: nome_usuario do gestor'; end if;
  if not exists (select 1 from private.gestores_para_notificar(v_cond_gestor) g where g = v_gestor) then
    raise exception 'FALHA: gestor não recebe avisos de gestão';
  end if;

  perform set_config('role', 'authenticated', true);

  -- (b) síndico morador continua síndico
  perform set_config('request.jwt.claims', json_build_object('sub', v_sind)::text, true);
  if not private.is_sindico(4) then raise exception 'FALHA (b): síndico morador perdeu o acesso'; end if;

  -- (c2) gestor é síndico só do condomínio dele
  perform set_config('request.jwt.claims', json_build_object('sub', v_gestor)::text, true);
  if not private.is_sindico(v_cond_gestor) then raise exception 'FALHA (c2): gestor não é síndico do condomínio dele'; end if;
  if private.is_sindico(4) then raise exception 'FALHA (c2): gestor virou síndico de outro condomínio'; end if;

  -- (d) não vê ocorrências de outro condomínio
  select count(*) into n from public."Ocorrencias" where condominio_id = 4;
  if n <> 0 then raise exception 'FALHA (d): gestor vê ocorrências do condomínio 4'; end if;

  -- (e) meu_perfil do gestor
  p := public.meu_perfil();
  if p ->> 'papel' <> 'SINDICO' or (p ->> 'profissional')::boolean is not true
     or jsonb_array_length(p -> 'condominios') <> 1 or (p ->> 'condominio_id')::bigint <> v_cond_gestor then
    raise exception 'FALHA (e): meu_perfil do gestor = %', p;
  end if;

  -- (f) gestor sem condomínio
  perform set_config('request.jwt.claims', json_build_object('sub', v_sem)::text, true);
  p := public.meu_perfil();
  if jsonb_array_length(p -> 'condominios') <> 0 or p -> 'condominio_id' <> 'null'::jsonb then
    raise exception 'FALHA (f): gestor sem condomínio = %', p;
  end if;

  raise exception 'OK';
end $$;
