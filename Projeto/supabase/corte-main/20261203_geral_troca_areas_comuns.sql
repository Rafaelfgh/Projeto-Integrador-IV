-- RODAR SÓ QUANDO a categoria "Geral" for para a main / site oficial (não é migração automática).
-- Troca "Áreas Comuns" por "Geral": a Geral passa a ser listada, Áreas Comuns some, as ocorrências antigas
-- e as especialidades mudam. Depois disso a versão de teste e a oficial mostram a mesma lista.
update public.categorias_ocorrencia set ativo = true where slug = 'geral';
update public.categorias_ocorrencia set ativo = false where slug = 'areas_comuns';
update public."Ocorrencias" set categoria = 'geral' where categoria = 'areas_comuns';
delete from public.funcionario_especialidades where categoria = 'areas_comuns';
