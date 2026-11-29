// R.A.I.L.D.A • notificacoes.js — central de notificações para TODAS as páginas.
// Sino no cabeçalho com contador, painel (todas / não lidas), pop-ups, tempo real (Supabase Realtime), avisos do navegador
// e lembretes de prazo. Os avisos são criados no banco por gatilhos (sql/09_notificacoes.sql). Se a tabela ainda não existir,
// funciona em MODO LOCAL (só neste navegador): lembretes de prazo e avisos criados por Notificar.enviar().
//
// API pública (window.Notificar):
//   Notificar.enviar(usuarioId, { tipo, titulo, mensagem, link, chave, repetir })  → grava para um usuário (RPC rl_notificar)
//   Notificar.equipe({ tipo, titulo, mensagem, link, chave })                       → grava para bibliotecários e estagiários
//   Notificar.aviso(titulo, mensagem?, tipo?)                                       → só um pop-up, sem gravar
//   Notificar.abrir() / fechar() / marcarTodas() / recarregar()
(() => {
  'use strict';
  if (window.Notificar) return;

  const MAX = 50, PREFS = 'rl_notif_prefs';
  const $ = s => document.querySelector(s);
  const esc = v => String(v ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#039;' }[c]));
  const sb = () => window.supabaseClient || null;
  const lerJSON = (k, d) => { try { return JSON.parse(localStorage.getItem(k)) ?? d; } catch (_) { return d; } };
  const gravar = (k, v) => { try { localStorage.setItem(k, JSON.stringify(v)); } catch (_) {} };
  const eu = () => { const s = lerJSON('sessao_biblioteca', null); return s && +s.id > 0 ? s : null; };
  const ehEquipe = u => ['bibliotecario', 'estagiario'].includes(String(u?.cargo || '').toLowerCase());
  const prefs = () => ({ popups: true, navegador: false, ...lerJSON(PREFS, {}) });

  const TIPOS = {
    emprestimo: ['fa-book', 'azul'], reserva: ['fa-bookmark', 'roxo'], prazo: ['fa-clock', 'laranja'], suporte: ['fa-headset', 'verde'],
    feed: ['fa-newspaper', 'azul'], chat: ['fa-comments', 'verde'], moderacao: ['fa-shield-halved', 'laranja'], sistema: ['fa-gear', 'cinza'], info: ['fa-circle-info', 'azul']
  };
  const iconeDe = n => (n.tipo === 'prazo' && /atrasad/i.test(n.titulo || '')) ? ['fa-triangle-exclamation', 'vermelho'] : (TIPOS[n.tipo] || TIPOS.info);

  // só links relativos do próprio sistema (o banco é gravável pela chave pública: nunca confie no conteúdo)
  const linkSeguro = l => (typeof l === 'string' && /^[\w\-./]+\.html(#[\w\-]*)?$/.test(l)) ? l : '';

  let lista = [], modo = 'nuvem', aberto = false, filtro = 'todas', canal = null, timer = null, tick = null, sessaoId = null, tituloBase = document.title, iniciado = false;
  const chaveLocal = () => 'rl_notif_local_' + sessaoId;

  // ---------- tempo ----------
  function relativo(iso) {
    const t = new Date(iso).getTime(); if (!t) return '';
    const s = Math.max(0, (Date.now() - t) / 1000);
    if (s < 60) return 'agora'; if (s < 3600) return 'há ' + Math.floor(s / 60) + ' min'; if (s < 86400) return 'há ' + Math.floor(s / 3600) + ' h';
    if (s < 172800) return 'ontem'; return new Date(t).toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' });
  }

  // ---------- armazenamento ----------
  const tabelaAusente = e => !!e && (e.code === '42P01' || e.code === 'PGRST205' || /notificacoes/i.test(e.message || '') && /not exist|schema cache|could not find/i.test(e.message || ''));
  const salvarLocal = () => gravar(chaveLocal(), lista.slice(0, 100));
  const carregarLocal = () => { modo = 'local'; lista = lerJSON(chaveLocal(), []); renderTudo(); };

  async function carregar(anunciarNovas) {
    const u = eu(); if (!u) return;
    if (modo === 'local' || !sb()) return carregarLocal();
    const { data, error } = await sb().from('notificacoes').select('*').eq('usuario_id', u.id).order('created_at', { ascending: false }).limit(MAX);
    if (error) { if (tabelaAusente(error)) carregarLocal(); return; }
    const antigos = new Set(lista.map(n => n.id));
    const novas = anunciarNovas ? data.filter(n => !n.lida && !antigos.has(n.id)) : [];
    lista = data; renderTudo(); novas.slice(0, 3).reverse().forEach(anunciar);
  }

  function adicionarLocal(n) {
    const item = { id: 'l' + Date.now() + Math.random().toString(36).slice(2, 6), tipo: 'info', lida: false, created_at: new Date().toISOString(), ...n };
    if (item.chave && lista.some(o => o.chave === item.chave)) return null;   // não repete o mesmo aviso
    lista.unshift(item); salvarLocal(); renderTudo(); anunciar(item); return item;
  }

  // ---------- ações ----------
  async function marcar(id, lida = true) {
    const n = lista.find(x => String(x.id) === String(id)); if (!n || n.lida === lida) return;
    n.lida = lida; n.lida_em = lida ? new Date().toISOString() : null; renderTudo();
    if (modo === 'local') return salvarLocal();
    await sb().from('notificacoes').update({ lida, lida_em: n.lida_em }).eq('id', n.id);
  }
  async function marcarTodas() {
    const u = eu(); if (!u || !lista.some(n => !n.lida)) return;
    const agora = new Date().toISOString(); lista.forEach(n => { if (!n.lida) { n.lida = true; n.lida_em = agora; } }); renderTudo();
    if (modo === 'local') return salvarLocal();
    await sb().from('notificacoes').update({ lida: true, lida_em: agora }).eq('usuario_id', u.id).eq('lida', false);
  }
  async function remover(id) {
    lista = lista.filter(n => String(n.id) !== String(id)); renderTudo();
    if (modo === 'local') return salvarLocal();
    await sb().from('notificacoes').delete().eq('id', id);
  }
  async function limparLidas() {
    const u = eu(); if (!u) return; lista = lista.filter(n => !n.lida); renderTudo();
    if (modo === 'local') return salvarLocal();
    await sb().from('notificacoes').delete().eq('usuario_id', u.id).eq('lida', true);
  }
  function abrirItem(id) {
    const n = lista.find(x => String(x.id) === String(id)); if (!n) return;
    marcar(id, true); const l = linkSeguro(n.link); fechar();
    if (l) location.href = l;
  }

  // ---------- pop-ups e navegador ----------
  function anunciar(n) {
    const p = prefs(), live = $('#rlnLive'); if (live) live.textContent = (n.titulo || '') + '. ' + (n.mensagem || '');
    if (p.popups) toast(n);
    if (p.navegador && document.hidden && 'Notification' in window && Notification.permission === 'granted') {
      try { const x = new Notification(n.titulo || 'R.A.I.L.D.A', { body: n.mensagem || '', tag: 'rl-' + n.id }); x.onclick = () => { window.focus(); abrirItem(n.id); x.close(); }; } catch (_) {}
    }
  }
  function toast(n) {
    let c = $('#rlnToasts'); if (!c) { c = document.createElement('div'); c.id = 'rlnToasts'; document.body.appendChild(c); }
    const [ic, cor] = iconeDe(n), el = document.createElement('div'); el.className = 'rln-toast rln-' + cor; el.setAttribute('role', 'status');
    el.innerHTML = '<i class="fa-solid ' + ic + ' rln-ic"></i><div class="rln-tx"><b>' + esc(n.titulo) + '</b>' + (n.mensagem ? '<span>' + esc(n.mensagem) + '</span>' : '') + '</div><button type="button" class="rln-x" aria-label="Fechar">×</button>';
    let t; const sair = () => { clearTimeout(t); el.classList.add('saindo'); setTimeout(() => el.remove(), 250); };
    const arma = () => { t = setTimeout(sair, 7000); }; arma();
    el.addEventListener('mouseenter', () => clearTimeout(t)); el.addEventListener('mouseleave', arma);
    el.querySelector('.rln-x').onclick = e => { e.stopPropagation(); sair(); };
    el.onclick = () => { sair(); if (n.id !== undefined && lista.some(x => String(x.id) === String(n.id))) abrirItem(n.id); else if (linkSeguro(n.link)) location.href = n.link; };
    c.appendChild(el); while (c.children.length > 3) c.firstChild.remove();
  }

  // ---------- interface ----------
  function naoLidas() { return lista.filter(n => !n.lida).length; }
  function renderTudo() {
    const nl = naoLidas(), b = $('#rlNotif .rln-badge'); if (!b) return;
    b.hidden = !nl; b.textContent = nl > 9 ? '9+' : String(nl);
    $('#rlNotif .rln-btn').setAttribute('aria-label', nl ? 'Notificações (' + nl + ' não lidas)' : 'Notificações');
    document.title = (nl ? '(' + (nl > 9 ? '9+' : nl) + ') ' : '') + tituloBase;
    if (aberto) renderPainel();
  }
  function renderPainel() {
    const ul = $('#rlNotif .rln-lista'), itens = filtro === 'nao' ? lista.filter(n => !n.lida) : lista, p = prefs();
    $('#rlNotif .rln-aviso').hidden = modo !== 'local';
    $('#rlNotif').querySelectorAll('.rln-tab').forEach(t => t.setAttribute('aria-selected', t.dataset.f === filtro));
    $('#rlNotif .rln-marcar').disabled = !naoLidas(); $('#rlNotif .rln-limpar').disabled = !lista.some(n => n.lida);
    $('#rlnPopups').checked = p.popups; $('#rlnNav').checked = p.navegador && 'Notification' in window && Notification.permission === 'granted';
    $('#rlnNav').disabled = !('Notification' in window) || Notification.permission === 'denied';
    ul.innerHTML = itens.length ? itens.map(n => {
      const [ic, cor] = iconeDe(n);
      return '<li class="rln-item' + (n.lida ? '' : ' nova') + '" data-id="' + esc(n.id) + '"><button type="button" class="rln-corpo"><span class="rln-ic rln-' + cor + '"><i class="fa-solid ' + ic + '"></i></span>' +
        '<span class="rln-tx"><b>' + esc(n.titulo) + '</b>' + (n.mensagem ? '<span>' + esc(n.mensagem) + '</span>' : '') + '<small>' + relativo(n.created_at) + '</small></span>' +
        (n.lida ? '' : '<span class="rln-ponto" title="Não lida"></span>') + '</button><button type="button" class="rln-del" aria-label="Remover notificação" title="Remover"><i class="fa-solid fa-xmark"></i></button></li>';
    }).join('') : '<li class="rln-vazio"><i class="fa-regular fa-bell-slash"></i><span>' + (filtro === 'nao' ? 'Você está em dia.' : 'Nenhuma notificação por aqui.') + '</span></li>';
  }
  function abrir() { const w = $('#rlNotif'); if (!w) return; aberto = true; w.querySelector('.rln-panel').hidden = false; w.querySelector('.rln-btn').setAttribute('aria-expanded', 'true'); renderPainel(); }
  function fechar() { const w = $('#rlNotif'); aberto = false; if (!w) return; w.querySelector('.rln-panel').hidden = true; w.querySelector('.rln-btn').setAttribute('aria-expanded', 'false'); }

  function montar() {
    if ($('#rlNotif')) return true;
    const panel = $('.user-panel'); if (!panel) return false;
    const w = document.createElement('div'); w.id = 'rlNotif'; w.className = 'rln';
    w.innerHTML = '<button type="button" class="rln-btn" aria-label="Notificações" aria-haspopup="dialog" aria-expanded="false"><i class="fa-solid fa-bell"></i><span class="rln-badge" hidden>0</span></button>' +
      '<div class="rln-panel" role="dialog" aria-label="Notificações" hidden>' +
      '<div class="rln-topo"><strong>Notificações</strong><span class="rln-acoes"><button type="button" class="rln-marcar" title="Marcar todas como lidas"><i class="fa-solid fa-check-double"></i></button>' +
      '<button type="button" class="rln-cfg" title="Preferências" aria-expanded="false"><i class="fa-solid fa-sliders"></i></button></span></div>' +
      '<div class="rln-prefs" hidden><label><input type="checkbox" id="rlnPopups"> Mostrar pop-ups na tela</label><label><input type="checkbox" id="rlnNav"> Avisos do navegador (com a aba em segundo plano)</label></div>' +
      '<div class="rln-aviso" hidden>Modo local: os avisos ficam só neste navegador. Rode <code>sql/09_notificacoes.sql</code> no Supabase para receber em tempo real e em qualquer aparelho.</div>' +
      '<div class="rln-tabs" role="tablist"><button type="button" class="rln-tab" role="tab" data-f="todas" aria-selected="true">Todas</button><button type="button" class="rln-tab" role="tab" data-f="nao" aria-selected="false">Não lidas</button></div>' +
      '<ul class="rln-lista"></ul><div class="rln-rodape"><button type="button" class="rln-limpar">Limpar lidas</button></div></div>' +
      '<div class="rln-sr" role="status" aria-live="polite" id="rlnLive"></div>';
    const ref = panel.querySelector('.rl-user'); ref ? panel.insertBefore(w, ref) : panel.prepend(w);

    w.querySelector('.rln-btn').onclick = e => { e.stopPropagation(); aberto ? fechar() : abrir(); };
    w.querySelector('.rln-marcar').onclick = marcarTodas;
    w.querySelector('.rln-limpar').onclick = limparLidas;
    w.querySelectorAll('.rln-tab').forEach(t => t.onclick = () => { filtro = t.dataset.f; renderPainel(); });
    w.querySelector('.rln-cfg').onclick = e => { const pf = w.querySelector('.rln-prefs'); pf.hidden = !pf.hidden; e.currentTarget.setAttribute('aria-expanded', String(!pf.hidden)); };
    w.querySelector('#rlnPopups').onchange = e => gravar(PREFS, { ...prefs(), popups: e.target.checked });
    w.querySelector('#rlnNav').onchange = async e => {
      if (!e.target.checked) return gravar(PREFS, { ...prefs(), navegador: false });
      let perm = Notification.permission; if (perm === 'default') perm = await Notification.requestPermission();
      const ok = perm === 'granted'; gravar(PREFS, { ...prefs(), navegador: ok }); renderPainel();
    };
    w.querySelector('.rln-lista').onclick = e => {
      const li = e.target.closest('.rln-item'); if (!li) return;
      if (e.target.closest('.rln-del')) remover(li.dataset.id); else abrirItem(li.dataset.id);
    };
    w.querySelector('.rln-panel').onclick = e => e.stopPropagation();
    return true;
  }

  // ---------- tempo real, polling e prazos ----------
  function ligarTempoReal(u) {
    if (!sb() || modo === 'local') return;
    try {
      canal = sb().channel('rl-notif-' + u.id).on('postgres_changes', { event: '*', schema: 'public', table: 'notificacoes', filter: 'usuario_id=eq.' + u.id }, p => {
        if (p.eventType === 'DELETE') { lista = lista.filter(n => String(n.id) !== String(p.old?.id)); return renderTudo(); }
        const n = p.new; if (!n) return; const i = lista.findIndex(x => x.id === n.id);
        const reanuncia = !n.lida && (i < 0 || new Date(n.created_at) > new Date(lista[i].created_at));
        if (i >= 0) lista[i] = n; else lista.unshift(n);
        lista.sort((a, b) => new Date(b.created_at) - new Date(a.created_at)); lista = lista.slice(0, MAX); renderTudo(); if (reanuncia) anunciar(n);
      }).subscribe();
    } catch (_) {}
  }
  async function verificarPrazos(u) {
    const hoje = new Date().toISOString().slice(0, 10), k = 'rl_prazos_' + u.id; if (localStorage.getItem(k) === hoje) return;
    if (modo === 'nuvem') {
      const { error } = await sb().rpc('rl_verificar_prazos', { p_usuario: u.id });
      if (!error) { localStorage.setItem(k, hoje); return carregar(true); }
      if (!tabelaAusente(error) && !/rl_verificar_prazos|function/i.test(error.message || '')) return; carregarLocal();
    }
    // modo local: calcula os lembretes aqui mesmo
    if (!sb()) return;
    const { data } = await sb().from('emprestimos').select('id,livro_id,data_devolucao_prevista,status').eq('usuario_id', u.id).is('data_devolucao_real', null);
    (data || []).filter(e => e.status !== 'Devolvido' && e.data_devolucao_prevista).forEach(e => {
      const d = new Date(e.data_devolucao_prevista), liv = (window.acervoCompleto || []).find(l => +l.id === +e.livro_id), nome = '“' + (liv?.titulo_principal || 'um livro') + '”', f = d.toLocaleDateString('pt-BR');
      if (d < new Date()) adicionarLocal({ tipo: 'prazo', titulo: 'Empréstimo atrasado', mensagem: nome + ' venceu em ' + f + '.', link: 'minha-area.html#leituras', chave: 'prazo:' + e.id + ':atrasado' });
      else if (d < new Date(Date.now() + 2 * 864e5)) adicionarLocal({ tipo: 'prazo', titulo: 'Devolução se aproxima', mensagem: nome + ' vence em ' + f + '.', link: 'minha-area.html#leituras', chave: 'prazo:' + e.id + ':vence' });
    });
    localStorage.setItem(k, hoje);
  }

  // ---------- ciclo de vida ----------
  function desmontar() {
    if (canal && sb()) { try { sb().removeChannel(canal); } catch (_) {} } canal = null; clearInterval(timer); clearInterval(tick);
    $('#rlNotif')?.remove(); $('#rlnToasts')?.remove(); lista = []; aberto = false; document.title = tituloBase; iniciado = false;
  }
  async function iniciar() {
    const u = eu(); if (!u) return desmontar();
    if (iniciado && sessaoId === u.id) return; if (iniciado) desmontar();
    iniciado = true; sessaoId = u.id; modo = 'nuvem';
    let n = 0; while (!(window.supabaseClient) && n++ < 50) await new Promise(r => setTimeout(r, 100));   // espera o script.js criar o cliente
    n = 0; while (!$('.user-panel .rl-user') && n++ < 30) await new Promise(r => setTimeout(r, 100));       // espera o header.js montar o menu
    if (!eu() || !montar()) return;
    await carregar(false); ligarTempoReal(u); verificarPrazos(u);
    timer = setInterval(() => { if (!document.hidden) carregar(true); }, 60000);
    tick = setInterval(() => { if (aberto) renderPainel(); }, 60000);
  }

  document.addEventListener('click', e => { if (aberto && !e.target.closest('#rlNotif')) fechar(); });
  document.addEventListener('keydown', e => { if (e.key === 'Escape' && aberto) { fechar(); $('#rlNotif .rln-btn')?.focus(); } });
  document.addEventListener('visibilitychange', () => { if (!document.hidden && iniciado) carregar(true); });
  window.addEventListener('storage', e => { if (e.key === 'sessao_biblioteca') iniciar(); });
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', iniciar); else iniciar();

  // ---------- API ----------
  const rpc = (fn, args) => sb() ? sb().rpc(fn, args).then(r => !r.error).catch(() => false) : Promise.resolve(false);
  window.Notificar = {
    async enviar(usuarioId, n = {}) {
      if (modo === 'nuvem' && await rpc('rl_notificar', { p_usuario: +usuarioId, p_tipo: n.tipo || 'info', p_titulo: n.titulo || 'Aviso', p_mensagem: n.mensagem || null, p_link: n.link || null, p_chave: n.chave || null, p_repetir: !!n.repetir })) return true;
      if (+usuarioId === +eu()?.id) return !!adicionarLocal({ tipo: n.tipo || 'info', titulo: n.titulo || 'Aviso', mensagem: n.mensagem, link: n.link, chave: n.chave }); return false;
    },
    equipe: n => rpc('rl_notificar_equipe', { p_tipo: n?.tipo || 'info', p_titulo: n?.titulo || 'Aviso', p_mensagem: n?.mensagem || null, p_link: n?.link || null, p_chave: n?.chave || null, p_excluir: eu()?.id || null, p_repetir: false }),
    aviso: (titulo, mensagem, tipo) => toast({ titulo, mensagem, tipo: tipo || 'info' }),
    abrir, fechar, marcarTodas, recarregar: () => carregar(false)
  };
})();
