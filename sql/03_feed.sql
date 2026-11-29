-- R.A.I.L.D.A • Feed social da Minha Área — execute UMA vez no SQL Editor do Supabase.
create table if not exists feed_posts (
  id bigint generated always as identity primary key,
  usuario_id bigint not null references usuarios_sistema(id) on delete cascade,
  nome_usuario text, tipo text not null default 'geral', texto text not null check (char_length(texto) <= 500),
  livro_id bigint, livro_externo_titulo text, nota smallint check (nota between 1 and 5),
  curtidas bigint[] not null default '{}', comentarios jsonb not null default '[]',
  created_at timestamptz not null default now());
create index if not exists idx_feed_posts_data on feed_posts (created_at desc);
-- ATENÇÃO: política permissiva (o app usa login próprio). Ao migrar para Supabase Auth, restrinja por auth.uid().
alter table feed_posts enable row level security;
drop policy if exists venous_anon_all on feed_posts;
create policy venous_anon_all on feed_posts for all to anon using (true) with check (true);
alter table feed_posts replica identity full;
do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and tablename='feed_posts') then
    alter publication supabase_realtime add table feed_posts; end if;
end $$;

-- Moderação (bibliotecário e estagiário): status publicado | pendente | removido
alter table feed_posts add column if not exists status text not null default 'publicado';
alter table feed_posts add column if not exists motivo text;
alter table feed_posts add column if not exists denuncias jsonb not null default '[]';
alter table feed_posts add column if not exists moderado_por text;
create index if not exists idx_feed_posts_status on feed_posts (status);

-- Fotos/GIFs e vários livros por post
alter table feed_posts add column if not exists livros jsonb not null default '[]';
alter table feed_posts add column if not exists midias jsonb not null default '[]';
-- Perfis (foto, bio, cidade, gêneros). Foto = imagem 256px em data URL; para escala maior, migre para o Supabase Storage.
create table if not exists perfis (
  usuario_id bigint primary key references usuarios_sistema(id) on delete cascade,
  foto text, bio text, cidade text, livro_favorito text, generos jsonb not null default '[]', updated_at timestamptz default now());
alter table perfis enable row level security;
drop policy if exists venous_anon_all on perfis;
create policy venous_anon_all on perfis for all to anon using (true) with check (true);
