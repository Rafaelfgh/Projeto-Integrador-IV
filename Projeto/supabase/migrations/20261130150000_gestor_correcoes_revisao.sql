-- Correções da revisão final do gestor de condomínios.
-- (1) Funcionarios volta a aceitar gravação direta só do Master: o síndico cadastra/remove pela
--     Edge Function gerenciar-funcionario (chave do servidor). Sem isso, um síndico podia criar uma linha
--     com o id de outra conta e transformá-la em funcionário do condomínio dele.
-- (2) Buscar gestor pelo @ (e ver e-mail/telefone): só Master de condomínio ATIVO.
-- (3) O gestor enxerga a própria foto no Storage (o upsert de "Trocar foto" precisa disso).

drop policy if exists funcionarios_insert on public."Funcionarios";
create policy funcionarios_insert on public."Funcionarios" for insert to authenticated with check (private.is_master(condominio_id));
drop policy if exists funcionarios_update on public."Funcionarios";
create policy funcionarios_update on public."Funcionarios" for update to authenticated
  using (private.is_master(condominio_id)) with check (private.is_master(condominio_id));
drop policy if exists funcionarios_delete on public."Funcionarios";
create policy funcionarios_delete on public."Funcionarios" for delete to authenticated using (private.is_master(condominio_id));

create or replace function public.buscar_sindico_profissional(p_usuario text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_usuario text := lower(regexp_replace(coalesce(p_usuario, ''), '[@\s]', '', 'g'));
begin
  if not exists (select 1 from public."Condominios" c where c.master_id = auth.uid() and c.status = 'ATIVO') then
    raise exception 'Só o Master de um condomínio aprovado busca gestores.' using errcode = '42501';
  end if;
  return (select jsonb_build_object('id', p.id, 'nome', p.nome, 'usuario', p.usuario, 'foto', p.foto,
                                    'telefone', p.telefone, 'email', p.email)
            from public.sindicos_profissionais p where p.usuario = v_usuario);
end $$;

drop policy if exists gestores_foto_select on storage.objects;
create policy gestores_foto_select on storage.objects for select to authenticated
  using (bucket_id = 'gestores' and (storage.foldername(name))[1] = (select auth.uid())::text);
