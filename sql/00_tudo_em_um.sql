-- =====================================================================================
-- R.A.I.L.D.A • 00_tudo_em_um.sql — instala o banco COMPLETO de uma vez.
-- Cole este arquivo inteiro no SQL Editor do Supabase e clique em Run. Seguro para rodar mais de uma vez.
-- (É a união de 01_base → 07_importacao e 09_notificacoes, nesta ordem. O 08_legado_opcional e o 99_corrigir_banco_existente ficam de fora.)
-- =====================================================================================


-- ################################################################################
-- ## 01_base.sql
-- ################################################################################
-- =====================================================================================
-- R.A.I.L.D.A • 01_base.sql — tabelas do NÚCLEO (acervo, usuários, empréstimos, reservas, favoritos,
-- resenhas, chat). Reproduz o esquema do projeto original. Seguro para rodar mais de uma vez.
--
-- SOBRE SEGURANÇA: o sistema usa login próprio (tabela usuarios_sistema), não o Supabase Auth.
-- Por isso as políticas abaixo liberam leitura e escrita ao papel `anon` (a chave pública do projeto).
-- Isso funciona, mas NÃO é seguro para dados pessoais reais. Veja sql/LEIAME.md (seção Segurança).
-- =====================================================================================

-- ---------- Tabelas de apoio ----------
create table if not exists situacao_exemplar (id smallint generated always as identity primary key, descricao varchar not null unique);
create table if not exists tipo_aquisicao     (id smallint generated always as identity primary key, descricao varchar not null unique);
insert into situacao_exemplar (descricao) values ('Disponível'), ('Emprestado'), ('Reservado'), ('Danificado'), ('Perdido'), ('Em reparo') on conflict (descricao) do nothing;
insert into tipo_aquisicao (descricao) values ('Compra'), ('Doação'), ('Permuta'), ('Outro') on conflict (descricao) do nothing;

-- ---------- Usuários (cargos: usuario | estagiario | bibliotecario) ----------
create table if not exists usuarios_sistema (
  id bigint generated always as identity primary key,
  nome varchar not null, usuario varchar not null unique, email varchar not null unique, senha varchar not null,
  telefone varchar, cargo varchar default 'usuario', departamento varchar,
  created_at timestamptz not null default now(), presencial_validado boolean default false, origem_id text);

-- ---------- Acervo (um registro por título; "exemplares" = quantidade de cópias) ----------
create table if not exists acervo (
  id bigint generated always as identity primary key,
  capa_url text, numero_tombo varchar, data_reg date, catalogador varchar, tipo_material varchar, isbn varchar, issn varchar,
  fonte_catalogacao varchar, codigo_idioma varchar, classificacao_cdu varchar, classificacao_cdd varchar, codigo_autor_cutter varchar, codigo_livro varchar,
  nome_pessoal varchar, autor_entidade varchar, titulo_principal varchar not null, subtitulo varchar, responsabilidade varchar, edicao varchar,
  local_publicacao varchar, editora varchar, data_publicacao varchar, descricao_fisica text, numero_paginas varchar, detalhes_fisicos text, dimensoes varchar,
  indicacao_serie varchar, notas_gerais text, nota_tese text, notas_resumo text, assunto text, data_aquisicao date, tipo_aquisicao varchar,
  em_desbaste boolean default false, created_at timestamptz not null default now(), assunto_geografico varchar, exemplares integer default 1,
  numero_chamada_local text, classificacao_geral text, condicao_capa text, entrada_secundaria_entidade text, entrada_secundaria_pessoal text,
  link_eletronico text, iniciais_assunto text, nota_bibliografia text, nota_conteudo text, preco numeric, updated_at timestamptz,
  etiqueta_impressa boolean not null default false, origem_id text);
create index if not exists idx_acervo_tombo on acervo (numero_tombo);
create index if not exists idx_acervo_titulo on acervo (titulo_principal);
create index if not exists idx_acervo_isbn on acervo (isbn);

-- ---------- Exemplares individuais (modelo detalhado, opcional) ----------
create table if not exists exemplar (
  id_exemplar bigint generated always as identity primary key,
  id_registro_bibliografico bigint not null references acervo(id) on delete cascade, numero_exemplar bigint not null,
  codigo_barras varchar not null unique, tombo_patrimonial varchar unique,
  id_situacao_exemplar smallint not null references situacao_exemplar(id), data_aquisicao date, id_tipo_aquisicao smallint references tipo_aquisicao(id), observacao text,
  data_cadastro timestamptz not null default now(), id_usuario_cadastro bigint not null, data_atualizacao timestamptz not null default now(), id_usuario_atualizacao bigint not null);

-- ---------- Empréstimos, reservas, favoritos e resenhas ----------
-- (se um livro ou usuário for apagado, o histórico de empréstimos/reservas é mantido com a referência vazia)
create table if not exists emprestimos (
  id bigint generated always as identity primary key,
  livro_id bigint references acervo(id) on delete set null, id_exemplar bigint references exemplar(id_exemplar) on delete set null,
  usuario_id bigint references usuarios_sistema(id) on delete set null,
  data_emprestimo timestamptz not null default now(), data_devolucao_prevista timestamptz, data_devolucao_real timestamptz,
  status varchar default 'Ativo', created_at timestamptz not null default now());
create index if not exists idx_emprestimos_livro on emprestimos (livro_id);
create index if not exists idx_emprestimos_usuario on emprestimos (usuario_id);
create index if not exists idx_emprestimos_status on emprestimos (status);
create table if not exists reservas (
  id bigint generated always as identity primary key,
  livro_id bigint references acervo(id) on delete set null, usuario_id bigint references usuarios_sistema(id) on delete set null,
  data_reserva timestamptz not null default now(), status varchar default 'Pendente', created_at timestamptz not null default now());
create index if not exists idx_reservas_livro on reservas (livro_id);
create index if not exists idx_reservas_usuario on reservas (usuario_id);
create table if not exists favoritos (
  id bigint generated always as identity primary key,
  usuario_id bigint references usuarios_sistema(id) on delete cascade, livro_id bigint references acervo(id) on delete cascade,
  created_at timestamptz not null default now());
create index if not exists idx_favoritos_usuario on favoritos (usuario_id);
create table if not exists resenhas (
  id bigint generated always as identity primary key,
  livro_id bigint references acervo(id) on delete cascade, usuario_id bigint references usuarios_sistema(id) on delete cascade,
  nome_usuario varchar, nota smallint check (nota is null or nota between 1 and 5), comentario text not null,
  data_resenha timestamptz not null default now(), status varchar default 'pendente');            -- pendente | aprovada | rejeitada
create index if not exists idx_resenhas_livro on resenhas (livro_id);

-- ---------- Chat e clubes de leitura ----------
create table if not exists chats_grupos (
  id bigint generated always as identity primary key,
  nome varchar not null, tipo varchar default 'grupo', criador_id bigint, livro_atual_id bigint,
  livro_externo_titulo varchar, livro_externo_capa text, livro_externo_paginas integer, created_at timestamptz not null default now());
create table if not exists chat_membros (
  id bigint generated always as identity primary key,
  chat_id bigint references chats_grupos(id) on delete cascade, usuario_id bigint references usuarios_sistema(id) on delete cascade,
  joined_at timestamptz not null default now(), unique (chat_id, usuario_id));
create table if not exists chat_mensagens (
  id bigint generated always as identity primary key,
  chat_id bigint references chats_grupos(id) on delete cascade, usuario_id bigint, nome_usuario varchar, texto text not null,
  created_at timestamptz not null default now());
create index if not exists idx_chat_msg_chat_data on chat_mensagens (chat_id, created_at desc);
create table if not exists progresso_leitura (                                                    -- progresso no livro do clube (o app faz upsert por chat_id + usuario_id)
  id bigint generated always as identity primary key,
  chat_id bigint references chats_grupos(id) on delete cascade, usuario_id bigint, pagina_atual integer default 0, total_paginas integer,
  updated_at timestamptz not null default now(), unique (chat_id, usuario_id));

-- ---------- Acesso (RLS) das tabelas do núcleo (o chat é tratado em 02_chat.sql) ----------
do $$ declare t text; begin
  foreach t in array array['usuarios_sistema','acervo','emprestimos','reservas','favoritos','resenhas','situacao_exemplar','tipo_aquisicao','exemplar'] loop
    execute format('alter table %I enable row level security', t);
    execute format('drop policy if exists rl_app_total on %I', t);
    execute format('create policy rl_app_total on %I for all to anon, authenticated using (true) with check (true)', t);
  end loop;
end $$;


-- ################################################################################
-- ## 02_chat.sql
-- ################################################################################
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


-- ################################################################################
-- ## 03_feed.sql
-- ################################################################################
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


-- ################################################################################
-- ## 04_desbaste_e_suporte.sql
-- ################################################################################
-- R.A.I.L.D.A • Desbaste (registro permanente na nuvem), mensagens de suporte. Execute uma vez no SQL Editor do Supabase.
create table if not exists desbastes (
  id bigint generated always as identity primary key,
  livro_id bigint,                      -- sem FK de propósito: o registro permanece mesmo se o livro for excluído
  tombo text, titulo text not null, autor text, cdd text, capa_url text,
  motivo text not null check (motivo in ('espaco','desatualizado','avariado','permuta','doacao')),
  destino text,                         -- obrigatório na aplicação para permuta e doação
  observacao text,
  responsavel text, responsavel_id bigint,
  status text not null default 'desbastado' check (status in ('desbastado','revertido')),
  created_at timestamptz not null default now());
create index if not exists idx_desbastes_data on desbastes (created_at desc);
create index if not exists idx_desbastes_motivo on desbastes (motivo);
create table if not exists suporte_mensagens (
  id bigint generated always as identity primary key,
  usuario_id bigint, nome text, email text, categoria text, assunto text not null, mensagem text not null,
  status text not null default 'aberto' check (status in ('aberto','resolvido')), resposta text,
  created_at timestamptz not null default now());
-- ATENÇÃO: políticas permissivas (login próprio). Ao migrar para Supabase Auth, restrinja por auth.uid() e cargo.
alter table desbastes enable row level security; alter table suporte_mensagens enable row level security;
drop policy if exists venous_anon_all on desbastes; create policy venous_anon_all on desbastes for all to anon using (true) with check (true);
drop policy if exists venous_anon_all on suporte_mensagens; create policy venous_anon_all on suporte_mensagens for all to anon using (true) with check (true);


-- ################################################################################
-- ## 05_etiquetas.sql
-- ################################################################################
-- R.A.I.L.D.A • marca exemplares que já tiveram etiqueta impressa (filtro "nunca impressas"). Execute uma vez no SQL Editor.
alter table acervo add column if not exists etiqueta_impressa boolean not null default false;


-- ################################################################################
-- ## 06_personalizacao_leituras_storage.sql
-- ################################################################################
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


-- ################################################################################
-- ## 07_importacao.sql
-- ################################################################################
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


-- ################################################################################
-- ## 09_notificacoes.sql
-- ################################################################################
-- =====================================================================================
-- R.A.I.L.D.A • 09_notificacoes.sql — central de notificações (sino no cabeçalho de todas as páginas).
-- Cria a tabela `notificacoes`, a função de envio e os GATILHOS que avisam sozinhos quando algo acontece:
--   empréstimo registrado/devolvido/renovado · reserva feita/atendida · livro devolvido (avisa quem reservou)
--   mensagem de suporte (equipe) e resposta (usuário) · resenha pendente/aprovada · feed (curtidas, comentários,
--   denúncias, aprovação/remoção) · chat · livro desbastado · novo usuário · prazos (vence logo / atrasado).
-- Seguro para rodar mais de uma vez. Execute DEPOIS do 01_base.sql (e dos arquivos 02, 03 e 04 se usa chat, feed e desbaste;
-- gatilhos de tabelas que não existem são simplesmente ignorados).
-- ATENÇÃO: política permissiva ao papel anon (login próprio) — veja sql/LEIAME.md › Segurança.
-- =====================================================================================

create table if not exists notificacoes (
  id bigint generated always as identity primary key,
  usuario_id bigint not null references usuarios_sistema(id) on delete cascade,
  tipo text not null default 'info',            -- info | emprestimo | reserva | prazo | suporte | feed | chat | moderacao | sistema
  titulo text not null, mensagem text, link text,
  chave text,                                    -- evita duplicar o mesmo aviso (ex.: 'prazo:12:atrasado')
  lida boolean not null default false, lida_em timestamptz,
  created_at timestamptz not null default now());
create index if not exists idx_notif_usuario on notificacoes (usuario_id, lida, created_at desc);
create index if not exists idx_notif_chave   on notificacoes (usuario_id, chave) where chave is not null;

alter table notificacoes enable row level security;
drop policy if exists venous_anon_all on notificacoes;
create policy venous_anon_all on notificacoes for all to anon, authenticated using (true) with check (true);
alter table notificacoes replica identity full;
do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='notificacoes') then
    alter publication supabase_realtime add table notificacoes; end if;
end $$;

-- ---------- Envio ----------
-- Com `p_chave`: se já existe aviso NÃO lido com a mesma chave, apenas o atualiza; se já foi lido, só cria outro quando p_repetir = true.
create or replace function rl_notificar(p_usuario bigint, p_tipo text, p_titulo text, p_mensagem text default null,
                                        p_link text default null, p_chave text default null, p_repetir boolean default false)
returns void language plpgsql security definer set search_path = public as $$
declare v_id bigint; v_lida boolean;
begin
  if p_usuario is null then return; end if;
  if p_chave is not null then
    select id, lida into v_id, v_lida from notificacoes where usuario_id = p_usuario and chave = p_chave order by created_at desc limit 1;
    if v_id is not null then
      if not v_lida then
        update notificacoes set titulo = p_titulo, mensagem = p_mensagem, link = p_link, created_at = now() where id = v_id;
        return;
      elsif not p_repetir then return; end if;
    end if;
  end if;
  insert into notificacoes (usuario_id, tipo, titulo, mensagem, link, chave) values (p_usuario, p_tipo, p_titulo, p_mensagem, p_link, p_chave);
end $$;

-- Envia para toda a equipe (bibliotecário e estagiário), exceto quem causou o evento.
create or replace function rl_notificar_equipe(p_tipo text, p_titulo text, p_mensagem text default null, p_link text default null,
                                               p_chave text default null, p_excluir bigint default null, p_repetir boolean default false)
returns void language plpgsql security definer set search_path = public as $$
declare u record;
begin
  for u in select id from usuarios_sistema where lower(coalesce(cargo,'usuario')) in ('bibliotecario','estagiario') and (p_excluir is null or id <> p_excluir) loop
    perform rl_notificar(u.id, p_tipo, p_titulo, p_mensagem, p_link, case when p_chave is null then null else p_chave || ':' || u.id end, p_repetir);
  end loop;
end $$;

create or replace function rl_nome_livro(p_livro bigint) returns text language sql stable security definer set search_path = public as $$
  select coalesce((select titulo_principal from acervo where id = p_livro), 'um livro') $$;
create or replace function rl_nome_usuario(p_usuario bigint) returns text language sql stable security definer set search_path = public as $$
  select coalesce((select nome from usuarios_sistema where id = p_usuario), 'Alguém') $$;

-- ---------- Empréstimos ----------
create or replace function rl_trg_emprestimo() returns trigger language plpgsql security definer set search_path = public as $$
declare t text := rl_nome_livro(NEW.livro_id); r record;
begin
  if TG_OP = 'INSERT' then
    perform rl_notificar(NEW.usuario_id, 'emprestimo', 'Empréstimo registrado',
      '“' || t || '”' || case when NEW.data_devolucao_prevista is null then '' else ' — devolução até ' || to_char(NEW.data_devolucao_prevista at time zone 'America/Belem', 'DD/MM/YYYY') end,
      'minha-area.html#leituras', 'emp:' || NEW.id || ':novo');
  elsif TG_OP = 'UPDATE' then
    if NEW.status is distinct from OLD.status and NEW.status = 'Devolvido' then
      perform rl_notificar(NEW.usuario_id, 'emprestimo', 'Devolução registrada', '“' || t || '” foi devolvido. Obrigado!', 'minha-area.html#leituras', 'emp:' || NEW.id || ':devolvido');
      for r in select usuario_id from reservas where livro_id = NEW.livro_id and status = 'Pendente' and usuario_id is distinct from NEW.usuario_id loop
        perform rl_notificar(r.usuario_id, 'reserva', 'Livro reservado devolvido', '“' || t || '” foi devolvido e pode estar disponível para você.', 'minha-area.html#reservas', 'res:livro:' || NEW.livro_id || ':disp');
      end loop;
    elsif NEW.data_devolucao_prevista is distinct from OLD.data_devolucao_prevista and NEW.data_devolucao_prevista is not null and NEW.status is distinct from 'Devolvido' then
      perform rl_notificar(NEW.usuario_id, 'emprestimo', 'Prazo de devolução alterado',
        '“' || t || '” agora vence em ' || to_char(NEW.data_devolucao_prevista at time zone 'America/Belem', 'DD/MM/YYYY'), 'minha-area.html#leituras');
    end if;
  end if;
  return NEW;
end $$;

-- ---------- Reservas ----------
create or replace function rl_trg_reserva() returns trigger language plpgsql security definer set search_path = public as $$
declare t text := rl_nome_livro(NEW.livro_id);
begin
  if TG_OP = 'INSERT' then
    perform rl_notificar_equipe('reserva', 'Nova reserva', rl_nome_usuario(NEW.usuario_id) || ' reservou “' || t || '”.', 'catalogacao.html#reservas', null, NEW.usuario_id);
    perform rl_notificar(NEW.usuario_id, 'reserva', 'Reserva registrada', '“' || t || '” foi reservado para você. Avisaremos quando estiver disponível.', 'minha-area.html#reservas');
  elsif TG_OP = 'UPDATE' and NEW.status is distinct from OLD.status and NEW.status = 'Concluida' then
    perform rl_notificar(NEW.usuario_id, 'reserva', 'Reserva atendida', 'Sua reserva de “' || t || '” foi concluída.', 'minha-area.html#reservas');
  end if;
  return NEW;
end $$;

-- ---------- Suporte ----------
create or replace function rl_trg_suporte() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if TG_OP = 'INSERT' then
    perform rl_notificar_equipe('suporte', 'Nova mensagem de suporte', coalesce(NEW.nome, 'Visitante') || ': ' || left(NEW.assunto, 80), 'usuarios.html#mensagens', 'sup:' || NEW.id, NEW.usuario_id);
  elsif TG_OP = 'UPDATE' and NEW.status = 'resolvido' and OLD.status is distinct from 'resolvido' and NEW.usuario_id is not null then
    perform rl_notificar(NEW.usuario_id, 'suporte', 'Sua mensagem foi respondida', coalesce(left(NEW.resposta, 120), 'Atendimento concluído: ' || left(NEW.assunto, 80)), 'suporte.html', 'sup:' || NEW.id || ':resp');
  end if;
  return NEW;
end $$;

-- ---------- Resenhas ----------
create or replace function rl_trg_resenha() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if TG_OP = 'INSERT' and coalesce(NEW.status, 'pendente') = 'pendente' then
    perform rl_notificar_equipe('moderacao', 'Resenha aguardando aprovação', coalesce(NEW.nome_usuario, 'Um leitor') || ' resenhou “' || rl_nome_livro(NEW.livro_id) || '”.', 'catalogacao.html#planilha', 'resenha:' || NEW.id, NEW.usuario_id);
  elsif TG_OP = 'UPDATE' and NEW.status is distinct from OLD.status and NEW.status in ('aprovada', 'rejeitada') then
    perform rl_notificar(NEW.usuario_id, 'moderacao', case when NEW.status = 'aprovada' then 'Resenha aprovada' else 'Resenha não aprovada' end,
      'Sua resenha de “' || rl_nome_livro(NEW.livro_id) || '” foi ' || case when NEW.status = 'aprovada' then 'publicada.' else 'recusada pela equipe.' end, 'index.html', 'resenha:' || NEW.id || ':res');
  end if;
  return NEW;
end $$;

-- ---------- Feed ----------
create or replace function rl_trg_feed() returns trigger language plpgsql security definer set search_path = public as $$
declare x bigint; c jsonb;
begin
  if TG_OP = 'INSERT' then
    if NEW.status = 'pendente' then
      perform rl_notificar_equipe('moderacao', 'Publicação aguardando moderação', coalesce(NEW.nome_usuario, 'Um usuário') || ' publicou algo que precisa de revisão.', 'minha-area.html#moderacao', 'post:' || NEW.id, NEW.usuario_id);
    end if;
    return NEW;
  end if;
  if NEW.status is distinct from OLD.status then
    if NEW.status = 'removido' then
      perform rl_notificar(NEW.usuario_id, 'moderacao', 'Sua publicação foi removida', coalesce('Motivo: ' || NEW.motivo, 'Removida pela moderação.'), 'minha-area.html#feed', 'post:' || NEW.id || ':mod');
    elsif NEW.status = 'publicado' and OLD.status = 'pendente' then
      perform rl_notificar(NEW.usuario_id, 'moderacao', 'Publicação aprovada', 'Sua publicação já está visível no feed.', 'minha-area.html#feed', 'post:' || NEW.id || ':mod');
    end if;
  end if;
  if coalesce(array_length(NEW.curtidas, 1), 0) > coalesce(array_length(OLD.curtidas, 1), 0) then
    select v into x from unnest(NEW.curtidas) v where v <> all (coalesce(OLD.curtidas, '{}')) limit 1;
    if x is not null and x <> NEW.usuario_id then
      perform rl_notificar(NEW.usuario_id, 'feed', 'Nova curtida', rl_nome_usuario(x) || ' curtiu sua publicação.', 'minha-area.html#feed', 'like:' || NEW.id, true);
    end if;
  end if;
  if jsonb_array_length(coalesce(NEW.comentarios, '[]')) > jsonb_array_length(coalesce(OLD.comentarios, '[]')) then
    c := NEW.comentarios -> -1;
    if (c ->> 'uid')::bigint is distinct from NEW.usuario_id then
      perform rl_notificar(NEW.usuario_id, 'feed', 'Novo comentário', coalesce(c ->> 'nome', 'Alguém') || ': ' || left(coalesce(c ->> 'texto', ''), 100), 'minha-area.html#feed', null);
    end if;
  end if;
  if jsonb_array_length(coalesce(NEW.denuncias, '[]')) > jsonb_array_length(coalesce(OLD.denuncias, '[]')) then
    perform rl_notificar_equipe('moderacao', 'Publicação denunciada', 'Um post de ' || coalesce(NEW.nome_usuario, 'um usuário') || ' recebeu uma denúncia.', 'minha-area.html#moderacao', 'den:' || NEW.id);
  end if;
  return NEW;
end $$;

-- ---------- Chat ----------
create or replace function rl_trg_chat() returns trigger language plpgsql security definer set search_path = public as $$
declare m record; v_nome text;
begin
  select coalesce(nome, 'Chat') into v_nome from chats_grupos where id = NEW.chat_id;
  for m in select usuario_id from chat_membros where chat_id = NEW.chat_id and usuario_id <> NEW.usuario_id loop
    perform rl_notificar(m.usuario_id, 'chat', 'Nova mensagem em ' || coalesce(v_nome, 'Chat'), coalesce(NEW.nome_usuario, 'Alguém') || ': ' || left(NEW.texto, 100), 'minha-area.html#chat', 'chat:' || NEW.chat_id, true);
  end loop;
  return NEW;
end $$;

-- ---------- Desbaste e novos usuários ----------
create or replace function rl_trg_desbaste() returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform rl_notificar_equipe('sistema', 'Livro desbastado', '“' || left(NEW.titulo, 80) || '” saiu do acervo (' || NEW.motivo || ').', 'catalogacao.html#desbaste', null, NEW.responsavel_id);
  return NEW;
end $$;

create or replace function rl_trg_usuario() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if NEW.origem_id is null then   -- importações em massa não geram aviso
    perform rl_notificar_equipe('sistema', 'Novo usuário cadastrado', NEW.nome || case when coalesce(NEW.presencial_validado, false) then '' else ' — aguardando validação presencial.' end, 'usuarios.html#usuarios', null, NEW.id);
  end if;
  return NEW;
end $$;

-- ---------- Liga os gatilhos (ignora tabelas que ainda não existem) ----------
do $$ declare r record; begin
  for r in select * from (values
    ('emprestimos',       'rl_trg_emprestimo', 'insert or update'),
    ('reservas',          'rl_trg_reserva',    'insert or update'),
    ('suporte_mensagens', 'rl_trg_suporte',    'insert or update'),
    ('resenhas',          'rl_trg_resenha',    'insert or update'),
    ('feed_posts',        'rl_trg_feed',       'insert or update'),
    ('chat_mensagens',    'rl_trg_chat',       'insert'),
    ('desbastes',         'rl_trg_desbaste',   'insert'),
    ('usuarios_sistema',  'rl_trg_usuario',    'insert')) as v(tabela, fn, evento) loop
    if to_regclass('public.' || r.tabela) is not null then
      execute format('drop trigger if exists %I on %I', 'tg_' || r.fn, r.tabela);
      execute format('create trigger %I after %s on %I for each row execute function %I()', 'tg_' || r.fn, r.evento, r.tabela, r.fn);
    end if;
  end loop;
end $$;

-- ---------- Prazos (chamada pelo app ao abrir qualquer página, no máximo 1x por dia por navegador) ----------
-- Avisa o leitor de empréstimos que vencem em até 2 dias ou estão atrasados; a equipe recebe um resumo diário de atrasos.
create or replace function rl_verificar_prazos(p_usuario bigint) returns void language plpgsql security definer set search_path = public as $$
declare e record; n int; v_cargo text;
begin
  if p_usuario is null or p_usuario <= 0 then return; end if;
  delete from notificacoes where usuario_id = p_usuario and lida and created_at < now() - interval '60 days';
  for e in select id, livro_id, data_devolucao_prevista as d from emprestimos
           where usuario_id = p_usuario and data_devolucao_real is null and coalesce(status, 'Ativo') <> 'Devolvido' and data_devolucao_prevista is not null loop
    if e.d < now() then
      perform rl_notificar(p_usuario, 'prazo', 'Empréstimo atrasado', '“' || rl_nome_livro(e.livro_id) || '” venceu em ' || to_char(e.d at time zone 'America/Belem', 'DD/MM/YYYY') || '. Devolva assim que possível.', 'minha-area.html#leituras', 'prazo:' || e.id || ':atrasado');
    elsif e.d < now() + interval '2 days' then
      perform rl_notificar(p_usuario, 'prazo', 'Devolução se aproxima', '“' || rl_nome_livro(e.livro_id) || '” vence em ' || to_char(e.d at time zone 'America/Belem', 'DD/MM/YYYY') || '.', 'minha-area.html#leituras', 'prazo:' || e.id || ':vence');
    end if;
  end loop;
  select lower(coalesce(cargo, 'usuario')) into v_cargo from usuarios_sistema where id = p_usuario;
  if v_cargo in ('bibliotecario', 'estagiario') then
    select count(*) into n from emprestimos where data_devolucao_real is null and coalesce(status, 'Ativo') <> 'Devolvido' and data_devolucao_prevista < now();
    if n > 0 then
      perform rl_notificar(p_usuario, 'prazo', n || (case when n = 1 then ' empréstimo atrasado' else ' empréstimos atrasados' end), 'Confira a lista de empréstimos ativos.', 'catalogacao.html#emprestimos', 'atrasos:' || current_date);
    end if;
  end if;
end $$;
