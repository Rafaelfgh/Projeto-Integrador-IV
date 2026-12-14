-- Fotos que o morador anexa em ocorrências e reclamações (bucket 'anexos').
-- Antes de fechar o bucket (ver 20261214120100_anexos_privado.sql), as telas passam a
-- pedir links temporários; esta regra diz quem pode gerar esses links:
-- quem consegue ver a ocorrência ou a reclamação que usa a foto (o RLS dessas tabelas decide).
-- O banco guarda o caminho (fotos novas) ou o link público antigo, que termina em "/<caminho>".
create policy anexos_select_vinculado on storage.objects
  for select to authenticated
  using (
    bucket_id = 'anexos' and (
      exists (
        select 1 from public."Ocorrencias" o, unnest(o.anexos) a
        where a = objects.name or right(a, length(objects.name) + 1) = '/' || objects.name
      )
      or exists (
        select 1 from public."Reclamacoes" r, unnest(r.anexos) a
        where a = objects.name or right(a, length(objects.name) + 1) = '/' || objects.name
      )
    )
  );
