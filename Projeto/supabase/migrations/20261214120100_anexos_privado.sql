-- Fecha o bucket 'anexos': as fotos só abrem com link temporário (1 h) gerado para
-- quem tem permissão (regra anexos_select_vinculado). Rodar SÓ depois que o site
-- publicado (Habitare e VertHub) já estiver gerando links temporários.
update storage.buckets set public = false where id = 'anexos';
