-- R.A.I.L.D.A • Chat em tempo real — execute UMA vez no SQL Editor do Supabase.
-- Tabelas só são criadas se ainda não existirem (as existentes não são alteradas).
create table if not exists chats_grupos (
  id bigint generated always as identity primary key, nome text not null, tipo text not null default 'grupo',
  criador_id bigint, livro_atual_id bigint, livro_externo_titulo text, livro_externo_capa text,
  livro_externo_paginas int, created_at timestamptz not null default now());
create table if not exists chat_membros (
  chat_id bigint not null references chats_grupos(id) on delete cascade,
  usuario_id bigint not null references usuarios_sistema(id) on delete cascade, primary key (chat_id, usuario_id));
create table if not exists chat_mensagens (
  id bigint generated always as identity primary key, chat_id bigint not null references chats_grupos(id) on delete cascade,
  usuario_id bigint not null, nome_usuario text, texto text not null, created_at timestamptz not null default now());
create index if not exists idx_chat_msg_chat_data on chat_mensagens (chat_id, created_at desc);
create table if not exists progresso_leitura (
  chat_id bigint not null references chats_grupos(id) on delete cascade, usuario_id bigint not null,
  pagina_atual int default 0, total_paginas int, updated_at timestamptz default now(), primary key (chat_id, usuario_id));

-- Liga o Realtime (publicação) e libera o papel anon (o app usa login próprio, não o Supabase Auth).
-- ATENÇÃO: a política abaixo é permissiva. Ao migrar para Supabase Auth, restrinja por auth.uid().
do $$ declare t text; begin
  foreach t in array array['chats_grupos','chat_membros','chat_mensagens','progresso_leitura'] loop
    execute format('alter table %I enable row level security', t);
    execute format('drop policy if exists venous_anon_all on %I', t);
    execute format('create policy venous_anon_all on %I for all to anon using (true) with check (true)', t);
    execute format('alter table %I replica identity full', t);
    if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename=t) then
      execute format('alter publication supabase_realtime add table %I', t);
    end if;
  end loop;
end $$;
