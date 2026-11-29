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
