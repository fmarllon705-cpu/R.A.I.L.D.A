// R.A.I.L.D.A • busca-usuarios.js — mesmos campos da pesquisa do acervo, para escolher PESSOAS:
// critério (nome, usuário, e-mail, telefone, departamento) + texto livre + filtro por cargo + "Limpar tudo".
// Usado em: Nova conversa e Novo clube (chat) e Usuários Cadastrados (Gestão).
//   BuscaUsuarios.campos(host, onChange)  → desenha os campos em `host`; devolve { estado(), info(html) }
//   BuscaUsuarios.filtrar(lista, estado)  → aplica o estado (q, crit, cargo) à lista de usuários
(() => {
  'use strict';
  const CRIT = { all: 'Todos os campos', nome: 'Nome', usuario: 'Usuário (login)', email: 'E-mail', telefone: 'Telefone', departamento: 'Departamento' };
  const COL = { nome: ['nome'], usuario: ['usuario'], email: ['email'], telefone: ['telefone'], departamento: ['departamento'], all: ['nome', 'usuario', 'email', 'telefone', 'departamento'] };
  const CARGOS = { todos: 'Todos', usuario: 'Leitores', estagiario: 'Estagiários', bibliotecario: 'Bibliotecários' };
  const norm = t => String(t ?? '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
  const cargoDe = u => String(u?.cargo || 'usuario').toLowerCase();

  function filtrar(lista, { q = '', crit = 'all', cargo = 'todos' } = {}) {
    const termos = norm(q).split(/\s+/).filter(Boolean), cols = COL[crit] || COL.all;
    return (lista || []).filter(u => {
      if (cargo !== 'todos' && cargoDe(u) !== cargo) return false;
      if (!termos.length) return true;
      const txt = norm(cols.map(c => u[c]).join(' '));
      return termos.every(t => txt.includes(t));              // todas as palavras, em qualquer ordem
    });
  }

  function campos(host, onChange) {
    if (!host) return { estado: () => ({}), info() {} };
    let cargo = 'todos', timer = null;
    host.classList.add('busca-adv');
    host.innerHTML = '<div class="busca-linha"><select class="bu-crit" aria-label="Critério de busca">' + Object.entries(CRIT).map(([k, n]) => '<option value="' + k + '">' + n + '</option>').join('') + '</select>' +
      '<input type="text" class="bu-q" placeholder="Digite o que procura…" autocomplete="off" aria-label="Buscar pessoa"></div>' +
      '<div class="busca-filtros"><div class="chips">' + Object.entries(CARGOS).map(([k, n]) => '<button type="button" class="chip' + (k === 'todos' ? ' on' : '') + '" data-c="' + k + '">' + n + '</button>').join('') + '</div>' +
      '<button type="button" class="btn btn-outline btn-sm hidden bu-limpar"><i class="fa-solid fa-xmark"></i> Limpar tudo</button></div><div class="hint bu-info"></div>';
    const $ = s => host.querySelector(s);
    const estado = () => ({ q: $('.bu-q').value.trim(), crit: $('.bu-crit').value, cargo });
    const mudou = () => { const e = estado(); $('.bu-limpar').classList.toggle('hidden', !(e.q || e.crit !== 'all' || e.cargo !== 'todos')); onChange && onChange(e); };
    $('.bu-q').addEventListener('input', () => { clearTimeout(timer); timer = setTimeout(mudou, 150); });
    $('.bu-crit').addEventListener('change', mudou);
    host.querySelector('.chips').addEventListener('click', ev => { const b = ev.target.closest('.chip'); if (!b) return; cargo = b.dataset.c; host.querySelectorAll('.chip').forEach(c => c.classList.toggle('on', c === b)); mudou(); });
    $('.bu-limpar').addEventListener('click', () => { $('.bu-q').value = ''; $('.bu-crit').value = 'all'; cargo = 'todos'; host.querySelectorAll('.chip').forEach(c => c.classList.toggle('on', c.dataset.c === 'todos')); mudou(); $('.bu-q').focus(); });
    return { estado, info: html => { $('.bu-info').innerHTML = html; }, focar: () => $('.bu-q').focus(), reiniciar: () => { $('.bu-q').value = ''; $('.bu-crit').value = 'all'; cargo = 'todos'; host.querySelectorAll('.chip').forEach(c => c.classList.toggle('on', c.dataset.c === 'todos')); $('.bu-limpar').classList.add('hidden'); } };
  }
  window.BuscaUsuarios = { CRIT, CARGOS, filtrar, campos, cargoDe, norm };
})();
