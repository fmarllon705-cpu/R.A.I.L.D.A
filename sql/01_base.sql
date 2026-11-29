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
