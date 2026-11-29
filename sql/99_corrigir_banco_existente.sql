-- =====================================================================================
-- R.A.I.L.D.A • 99_corrigir_banco_existente.sql — PARA QUEM JÁ TEM UM BANCO EM FUNCIONAMENTO.
-- Não recria nada. Apenas garante o que as versões recentes do sistema precisam:
--   1) políticas que permitem ao app ALTERAR e APAGAR (em alguns bancos só existiam SELECT e INSERT em
--      usuarios_sistema e favoritos; com RLS ligado, um DELETE/UPDATE sem política não dá erro — ele simplesmente
--      não faz nada, e o sistema parece "apagar" sem apagar);
--   2) colunas novas usadas pelo sistema.
-- Pode rodar mais de uma vez. Só cria políticas; NÃO liga o RLS em tabelas onde ele está desligado.
-- ATENÇÃO: liberar UPDATE/DELETE ao papel anon é o que o app atual exige, mas é permissivo (veja sql/LEIAME.md › Segurança).
-- =====================================================================================
do $$ declare t text; begin
  foreach t in array array['usuarios_sistema','acervo','emprestimos','reservas','favoritos','resenhas'] loop
    if to_regclass('public.' || t) is not null then
      execute format('drop policy if exists rl_app_total on %I', t);
      execute format('create policy rl_app_total on %I for all to anon, authenticated using (true) with check (true)', t);
    end if;
  end loop;
end $$;
alter table if exists usuarios_sistema add column if not exists origem_id text;
alter table if exists acervo           add column if not exists origem_id text;
alter table if exists acervo           add column if not exists etiqueta_impressa boolean not null default false;
alter table if exists emprestimos      add column if not exists data_devolucao_real timestamptz;
-- 3) renomeia a coluna em_lixeira para em_desbaste (só se o banco ainda tiver o nome antigo)
do $$ begin
  if exists (select 1 from information_schema.columns where table_schema='public' and table_name='acervo' and column_name='em_lixeira')
     and not exists (select 1 from information_schema.columns where table_schema='public' and table_name='acervo' and column_name='em_desbaste') then
    alter table acervo rename column em_lixeira to em_desbaste;
  end if;
end $$;
