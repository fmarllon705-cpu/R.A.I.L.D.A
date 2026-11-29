-- =====================================================================================
-- R.A.I.L.D.A • 08_legado_opcional.sql — tabelas ANTIGAS (`livros` e `usuarios`).
-- O sistema atual NÃO usa estas tabelas (usa `acervo` e `usuarios_sistema`). Existem apenas porque faziam
-- parte do projeto original. Rode somente se quiser manter a compatibilidade; pode ignorar este arquivo.
-- =====================================================================================
create table if not exists livros (
  id bigint generated always as identity primary key, created_at timestamptz default now(), numero_tombo text,
  titulo_principal text not null, nome_pessoal text, classificacao_cdd text, capa_url text, em_desbaste boolean default false);
create table if not exists usuarios (
  id integer primary key, nome varchar not null, usuario varchar not null unique, email varchar not null unique, senha varchar not null,
  telefone varchar, cargo varchar, departamento varchar, presencial_validado boolean, criado_em timestamp);
do $$ declare t text; begin
  foreach t in array array['livros','usuarios'] loop
    execute format('alter table %I enable row level security', t);
    execute format('drop policy if exists rl_app_total on %I', t);
    execute format('create policy rl_app_total on %I for all to anon, authenticated using (true) with check (true)', t);
  end loop;
end $$;
