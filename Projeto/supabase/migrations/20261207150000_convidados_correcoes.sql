-- Correções da revisão dos convidados.
-- (1) CPF conferido com os dígitos verificadores (e sem todos os números iguais).
-- (2) Morador só vê liberações do apartamento criadas depois do próprio cadastro (quem se muda para o
--     apartamento não lê as listas do morador anterior). A portaria segue igual (só as válidas).
-- (3) Tabelas só de leitura pela API: tira os outros privilégios padrão.

create or replace function private.cpf_valido(p text) returns boolean
language plpgsql immutable set search_path = '' as $$
declare
  d    text := regexp_replace(coalesce(p, ''), '\D', '', 'g');
  soma int;
  dv   int;
begin
  if d !~ '^[0-9]{11}$' or d ~ '^(\d)\1{10}$' then return false; end if;
  for k in 9..10 loop
    soma := 0;
    for i in 1..k loop soma := soma + substr(d, i, 1)::int * (k + 2 - i); end loop;
    dv := (soma * 10) % 11;
    if dv = 10 then dv := 0; end if;
    if dv <> substr(d, k + 1, 1)::int then return false; end if;
  end loop;
  return true;
end $$;

create or replace function private.gravar_convidados(p_liberacao bigint, p_convidados jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c      jsonb;
  v_nome text;
  v_cpf  text;
begin
  if jsonb_typeof(p_convidados) is distinct from 'array' or jsonb_array_length(p_convidados) = 0 then
    raise exception 'Adicione pelo menos um convidado.' using errcode = '23514', hint = 'lista';
  end if;
  if jsonb_array_length(p_convidados) + (select count(*) from public.liberacao_convidados where liberacao_id = p_liberacao) > 50 then
    raise exception 'Uma liberação aceita até 50 convidados.' using errcode = '23514', hint = 'lista';
  end if;
  for c in select * from jsonb_array_elements(p_convidados) loop
    v_nome := btrim(coalesce(c ->> 'nome', ''));
    v_cpf  := regexp_replace(coalesce(c ->> 'cpf', ''), '\D', '', 'g');
    if char_length(v_nome) < 2 then
      raise exception 'Informe o nome de cada convidado.' using errcode = '23514', hint = 'nome';
    end if;
    if not private.cpf_valido(v_cpf) then
      raise exception 'O CPF de % não é válido. Confira os números.', v_nome using errcode = '23514', hint = 'cpf';
    end if;
    if private.contem_palavrao(v_nome) then
      raise exception 'O nome % tem palavras não permitidas.', v_nome using errcode = '23514', hint = 'palavrao';
    end if;
    insert into public.liberacao_convidados (liberacao_id, nome, cpf) values (p_liberacao, v_nome, v_cpf);
  end loop;
end $$;

create or replace function private.pode_ver_liberacao(l public.liberacoes) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
           select 1 from public."Moradores" m
            where m.id = auth.uid() and m.condominio_id = l.condominio_id and m.status = 'ATIVO'
              and upper(btrim(coalesce(m.bloco, ''))) = l.bloco and upper(btrim(m.apartamento)) = l.apartamento
              and m.created_at <= l.criada_em)
      or ((private.is_gestor(l.condominio_id) or private.is_porteiro(l.condominio_id))
          and l.cancelada_em is null and l.expira_em > now());
$$;

revoke insert, update, delete, truncate, references, trigger on public.liberacoes, public.liberacao_convidados from authenticated;
