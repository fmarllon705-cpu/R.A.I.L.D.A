-- =====================================================================================
-- R.A.I.L.D.A • 06_personalizacao_leituras_storage.sql  (execute UMA vez no SQL Editor do Supabase)
-- Cria: configuracoes_sistema (white-label), leituras_usuario, historico_paginas,
--       coluna progresso no feed, buckets de Storage e políticas.
-- SOBRE SEGURANÇA: o app usa login próprio (tabela usuarios_sistema), não o Supabase Auth.
--   * configuracoes_sistema: leitura pública; ESCRITA só pelas funções salvar_configuracoes /
--     restaurar_configuracoes, que validam id + senha + cargo 'bibliotecario' NO SERVIDOR (SECURITY DEFINER).
--     Escrita direta com a chave anon é negada por RLS.
--   * Demais tabelas e buckets: políticas permissivas para anon (como no restante do projeto).
--     Ao migrar para Supabase Auth, troque por políticas com auth.uid().
-- =====================================================================================

-- ---------- 1) Personalização (white-label) ----------
create table if not exists configuracoes_sistema (
  id int primary key default 1 check (id = 1),                 -- linha única
  nome_biblioteca text, logo_url text, logo_mini_url text, favicon_url text,
  cor_primaria text, cor_secundaria text, cor_destaque text, cor_fundo text, cor_cards text, cor_texto text,
  fonte text check (fonte in ('Inter','Poppins','Nunito','Lora')), raio_borda int check (raio_borda between 0 and 32),
  giphy_key text, updated_at timestamptz default now(), updated_by bigint);
alter table configuracoes_sistema enable row level security;
drop policy if exists cfg_leitura_publica on configuracoes_sistema;
create policy cfg_leitura_publica on configuracoes_sistema for select to anon, authenticated using (true);
-- (sem políticas de insert/update/delete: somente as funções abaixo, que ignoram o RLS, conseguem gravar)

create or replace function salvar_configuracoes(p_usuario_id bigint, p_senha text, p_dados jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from usuarios_sistema where id = p_usuario_id and senha = p_senha and lower(cargo) = 'bibliotecario') then
    raise exception 'Acesso negado: apenas bibliotecários podem alterar a personalização.';
  end if;
  insert into configuracoes_sistema as c (id, nome_biblioteca, logo_url, logo_mini_url, favicon_url, cor_primaria, cor_secundaria, cor_destaque, cor_fundo, cor_cards, cor_texto, fonte, raio_borda, giphy_key, updated_at, updated_by)
  values (1, left(p_dados->>'nome_biblioteca', 60), p_dados->>'logo_url', p_dados->>'logo_mini_url', p_dados->>'favicon_url',
          p_dados->>'cor_primaria', p_dados->>'cor_secundaria', nullif(p_dados->>'cor_destaque',''), p_dados->>'cor_fundo', p_dados->>'cor_cards', p_dados->>'cor_texto',
          coalesce(nullif(p_dados->>'fonte',''),'Inter'), coalesce((p_dados->>'raio_borda')::int, 8), nullif(p_dados->>'giphy_key',''), now(), p_usuario_id)
  on conflict (id) do update set nome_biblioteca = excluded.nome_biblioteca, logo_url = excluded.logo_url, logo_mini_url = excluded.logo_mini_url, favicon_url = excluded.favicon_url,
    cor_primaria = excluded.cor_primaria, cor_secundaria = excluded.cor_secundaria, cor_destaque = excluded.cor_destaque, cor_fundo = excluded.cor_fundo, cor_cards = excluded.cor_cards, cor_texto = excluded.cor_texto,
    fonte = excluded.fonte, raio_borda = excluded.raio_borda, giphy_key = excluded.giphy_key, updated_at = now(), updated_by = p_usuario_id;
end $$;

create or replace function restaurar_configuracoes(p_usuario_id bigint, p_senha text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from usuarios_sistema where id = p_usuario_id and senha = p_senha and lower(cargo) = 'bibliotecario') then
    raise exception 'Acesso negado: apenas bibliotecários podem restaurar o padrão.';
  end if;
  delete from configuracoes_sistema where id = 1;
end $$;
revoke all on function salvar_configuracoes(bigint, text, jsonb) from public; revoke all on function restaurar_configuracoes(bigint, text) from public;
grant execute on function salvar_configuracoes(bigint, text, jsonb) to anon, authenticated;
grant execute on function restaurar_configuracoes(bigint, text) to anon, authenticated;

-- ---------- 2) Leituras e histórico de páginas ----------
create table if not exists leituras_usuario (
  id bigint generated always as identity primary key,
  usuario_id bigint not null references usuarios_sistema(id) on delete cascade,
  origem text not null default 'acervo' check (origem in ('acervo','externo')),
  livro_id bigint, titulo text not null, autor text, isbn text, total_paginas int check (total_paginas is null or total_paginas > 0), capa_url text,
  status text not null default 'lendo' check (status in ('lendo','lido','quero')),
  pagina_atual int not null default 0 check (pagina_atual >= 0),
  iniciado_em timestamptz, concluido_em timestamptz, created_at timestamptz not null default now());
create index if not exists idx_leituras_usuario on leituras_usuario (usuario_id, status);
create table if not exists historico_paginas (
  id bigint generated always as identity primary key,
  leitura_id bigint not null references leituras_usuario(id) on delete cascade,
  usuario_id bigint not null references usuarios_sistema(id) on delete cascade,
  pagina_anterior int not null, pagina_atual int not null, paginas_lidas int not null default 0,   -- paginas_lidas = pagina_atual - pagina_anterior (ex.: 150 - 98 = 52)
  registrado_em timestamptz not null default now());
create index if not exists idx_hist_usuario_data on historico_paginas (usuario_id, registrado_em desc);
alter table leituras_usuario enable row level security; alter table historico_paginas enable row level security;
drop policy if exists venous_anon_all on leituras_usuario; create policy venous_anon_all on leituras_usuario for all to anon using (true) with check (true);
drop policy if exists venous_anon_all on historico_paginas; create policy venous_anon_all on historico_paginas for all to anon using (true) with check (true);

-- ---------- 3) Feed: cartão de progresso ----------
alter table feed_posts add column if not exists progresso jsonb;

-- ---------- 4) Storage ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('branding', 'branding', true, 2097152, array['image/png','image/jpeg','image/webp','image/svg+xml','image/x-icon','image/vnd.microsoft.icon']),
  ('capas-leitura', 'capas-leitura', true, 3145728, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;
drop policy if exists venous_storage_leitura on storage.objects; create policy venous_storage_leitura on storage.objects for select to anon using (bucket_id in ('branding','capas-leitura'));
drop policy if exists venous_storage_capas on storage.objects; create policy venous_storage_capas on storage.objects for insert to anon with check (bucket_id = 'capas-leitura');
-- Logos: o app só EXIBE o que estiver em configuracoes_sistema (gravável apenas via função protegida). O upload do arquivo em si
-- precisa ser liberado para o anon enquanto não houver Supabase Auth; com Auth, restrinja a bibliotecários (auth.uid()).
drop policy if exists venous_storage_branding on storage.objects; create policy venous_storage_branding on storage.objects for insert to anon with check (bucket_id = 'branding');
drop policy if exists venous_storage_branding_up on storage.objects; create policy venous_storage_branding_up on storage.objects for update to anon using (bucket_id = 'branding') with check (bucket_id = 'branding');
