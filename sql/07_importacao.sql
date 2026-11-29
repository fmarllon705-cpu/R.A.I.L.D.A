-- R.A.I.L.D.A • Importação: guarda de onde veio cada registro importado (evita duplicar ao importar o mesmo arquivo de novo).
-- OPCIONAL: sem estas colunas a importação funciona do mesmo jeito (evita duplicados pelo tombo e pelo login).
alter table acervo add column if not exists origem_id text;
alter table usuarios_sistema add column if not exists origem_id text;
create unique index if not exists idx_acervo_origem on acervo (origem_id) where origem_id is not null;
create unique index if not exists idx_usuarios_origem on usuarios_sistema (origem_id) where origem_id is not null;

-- Histórico das importações (guarda os ids gravados para poder apagar tudo que entrou por importação)
create table if not exists importacoes (
  uid text primary key, arquivo text, formato text, contagens jsonb, ids jsonb,
  criado_por bigint, criado_em timestamptz not null default now(), apagado_em timestamptz);
alter table importacoes enable row level security;
drop policy if exists venous_anon_all on importacoes; create policy venous_anon_all on importacoes for all to anon using (true) with check (true);
