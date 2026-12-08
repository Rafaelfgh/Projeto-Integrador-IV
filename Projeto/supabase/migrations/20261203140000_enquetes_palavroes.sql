-- Opções de enquete passam pelo mesmo filtro de palavrões dos avisos (a tela já confere; o banco garante)
drop trigger if exists trg_enquete_opcoes_palavroes on public.enquete_opcoes;
create trigger trg_enquete_opcoes_palavroes before insert or update on public.enquete_opcoes
for each row execute function private.tg_bloquear_palavroes('texto');
