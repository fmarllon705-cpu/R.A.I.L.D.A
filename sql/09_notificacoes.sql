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
