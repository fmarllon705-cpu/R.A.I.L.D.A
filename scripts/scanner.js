// R.A.I.L.D.A • scanner.js — leitura de código de barras (ISBN / tombo) pela câmera do celular, em qualquer busca de livro.
//
// Como lê: usa o BarcodeDetector nativo do navegador (Chrome/Edge/Android) e, onde ele não existe (iPhone/Safari,
// Firefox, computador), carrega a biblioteca ZXing pela internet. Sem câmera ao vivo (página sem HTTPS, permissão negada),
// o leitor oferece "Foto" (abre a câmera do aparelho e lê a imagem) e "Digitar".
//
// API (window.Scanner):
//   Scanner.ler({ titulo })                       → Promise<{ codigo, tipo } | null>   (tipo: 'isbn' | 'ean' | 'texto')
//   Scanner.anexar(input, aoLer, { evento })      → põe o botão 📷 dentro do campo; aoLer(codigo, leitura) roda após a leitura
//                                                   (evento:false não dispara o "input" do campo — use quando aoLer já faz a busca)
//   Scanner.achar(codigo, listaDeLivros)          → { livros, por: 'isbn' | 'tombo' | null }  (ISBN-10 ↔ ISBN-13, com ou sem hífen)
//   Scanner.armazenado(livro, codigo, por)        → o texto como está gravado no acervo (para preencher campos de busca)
//   Scanner.chaves(livro)                         → texto com ISBN (de vários jeitos) e tombo, para incluir em buscas
//   Scanner.aviso(texto)                          → mensagem rápida na parte de baixo da tela
(() => {
  'use strict';
  if (window.Scanner) return;

  const ZX_URL = 'https://cdn.jsdelivr.net/npm/@zxing/library@0.21.3/umd/index.min.js';
  const FORMATOS = ['ean_13', 'ean_8', 'upc_a', 'upc_e', 'code_128', 'code_39', 'itf', 'qr_code'];

  // ---------- ISBN / códigos ----------
  const dig = s => String(s ?? '').replace(/[^0-9Xx]/g, '').toUpperCase();
  const dv13 = b => { let s = 0; for (let i = 0; i < 12; i++) s += (+b[i]) * (i % 2 ? 3 : 1); return String((10 - s % 10) % 10); };
  const ok13 = d => /^\d{13}$/.test(d) && dv13(d) === d[12];
  const ok10 = d => { if (!/^\d{9}[\dX]$/.test(d)) return false; let s = 0; for (let i = 0; i < 10; i++) s += (10 - i) * (d[i] === 'X' ? 10 : +d[i]); return s % 11 === 0; };
  const para13 = d => ok10(d) ? '978' + d.slice(0, 9) + dv13('978' + d.slice(0, 9)) : '';
  const para10 = d => { if (!ok13(d) || !d.startsWith('978')) return ''; const b = d.slice(3, 12); let s = 0; for (let i = 0; i < 9; i++) s += (10 - i) * (+b[i]); const c = (11 - s % 11) % 11; return b + (c === 10 ? 'X' : String(c)); };
  const equivalentes = d => [d, para13(d), para10(d)].filter(Boolean);
  const isbnsDe = l => {
    const f = String(l?.isbn ?? ''), g = f.match(/[\dXx][\dXx-]{8,16}[\dXx]/g) || [], t = dig(f);
    if (!g.length && (t.length === 10 || t.length === 13)) g.push(f);
    return g;
  };
  const semZeros = s => { const t = String(s ?? '').trim().toLowerCase(); return /^\d+$/.test(t) ? t.replace(/^0+(?=\d)/, '') : t; };

  function interpretar(raw) {                    // devolve null para leituras erradas (dígito verificador não confere)
    const t = String(raw ?? '').trim(); if (!t) return null; const d = dig(t);
    if (/^\d{13}$/.test(d)) return ok13(d) ? { codigo: d, tipo: /^97[89]/.test(d) ? 'isbn' : 'ean', checado: true } : null;
    if (/^\d{9}[\dX]$/.test(d) && t.length <= 13) return ok10(d) ? { codigo: d, tipo: 'isbn', checado: true } : null;
    if (/^\d{8}$|^\d{12}$/.test(d)) return { codigo: d, tipo: 'ean', checado: false };
    return { codigo: t, tipo: 'texto', checado: false };
  }

  function achar(codigo, lista) {
    const t = String(codigo ?? '').trim(); if (!t) return { livros: [], por: null };
    const d = dig(t), alvo = new Set(/^\d{9}[\dX]$|^\d{13}$/.test(d) ? equivalentes(d) : []);
    let livros = alvo.size ? (lista || []).filter(l => isbnsDe(l).some(x => alvo.has(dig(x)))) : [];
    if (livros.length) return { livros, por: 'isbn' };
    const nt = semZeros(t);
    livros = (lista || []).filter(l => String(l.numero_tombo ?? '').trim() !== '' && semZeros(l.numero_tombo) === nt);
    return { livros, por: livros.length ? 'tombo' : null };
  }
  function armazenado(l, codigo, por) {
    if (por === 'tombo') return String(l.numero_tombo ?? '');
    const alvo = new Set(equivalentes(dig(codigo))); return isbnsDe(l).find(x => alvo.has(dig(x))) || String(l.isbn ?? '');
  }
  function chaves(l) {
    const out = []; isbnsDe(l).forEach(x => { out.push(x, ...equivalentes(dig(x))); }); if (l?.numero_tombo) out.push(String(l.numero_tombo));
    return [...new Set(out)].join(' ');
  }

  // ---------- avisos e som ----------
  function aviso(texto) {
    let t = document.getElementById('scnToast'); if (!t) { t = document.createElement('div'); t.id = 'scnToast'; t.setAttribute('role', 'status'); document.body.appendChild(t); }
    t.textContent = texto; t.classList.add('on'); clearTimeout(aviso._t); aviso._t = setTimeout(() => t.classList.remove('on'), 4200);
  }
  function bip() {
    try { navigator.vibrate?.(60); const C = window.AudioContext || window.webkitAudioContext; if (!C) return; const c = new C(), o = c.createOscillator(), g = c.createGain();
      o.type = 'sine'; o.frequency.value = 1100; g.gain.value = 0.08; o.connect(g); g.connect(c.destination); o.start(); setTimeout(() => { o.stop(); c.close(); }, 110); } catch (_) {}
  }

  // ---------- motores de leitura ----------
  let detector = null, zxP = null;
  async function getDetector() {
    if (detector !== null) return detector || null;
    try {
      if (!('BarcodeDetector' in window)) throw 0;
      const sup = await BarcodeDetector.getSupportedFormats?.(), fm = sup ? FORMATOS.filter(f => sup.includes(f)) : FORMATOS;
      detector = fm.length ? new BarcodeDetector({ formats: fm }) : false;
    } catch (_) { detector = false; }
    return detector || null;
  }
  const carregarZX = () => zxP || (zxP = new Promise((res, rej) => {
    if (window.ZXing) return res(window.ZXing);
    const s = document.createElement('script'); s.src = ZX_URL; s.crossOrigin = 'anonymous';
    s.onload = () => window.ZXing ? res(window.ZXing) : rej(new Error('ZXing indisponível'));
    s.onerror = () => { zxP = null; rej(new Error('Não consegui carregar a biblioteca de leitura (sem internet?).')); };
    document.head.appendChild(s);
  }));
  async function zxLeitor() {
    const ZX = await carregarZX(), hints = new Map();
    hints.set(ZX.DecodeHintType.POSSIBLE_FORMATS, ['EAN_13', 'EAN_8', 'UPC_A', 'UPC_E', 'CODE_128', 'CODE_39', 'ITF', 'QR_CODE'].map(f => ZX.BarcodeFormat[f]).filter(v => v !== undefined));
    hints.set(ZX.DecodeHintType.TRY_HARDER, true);
    const r = new ZX.MultiFormatReader();
    return canvas => { try { const bmp = new ZX.BinaryBitmap(new ZX.HybridBinarizer(new ZX.HTMLCanvasElementLuminanceSource(canvas))); return r.decode(bmp, hints).getText(); } catch (_) { return null; } };
  }
  async function decodificarFoto(file) {
    let bmp; try { bmp = await createImageBitmap(file); } catch (_) {
      bmp = await new Promise((ok, no) => { const i = new Image(); i.onload = () => ok(i); i.onerror = no; i.src = URL.createObjectURL(file); });
    }
    const w = bmp.width || bmp.naturalWidth, h = bmp.height || bmp.naturalHeight, det = await getDetector();
    if (det) { try { const r = await det.detect(bmp); const v = r.map(x => interpretar(x.rawValue)).find(Boolean); if (v) return v; } catch (_) {} }
    const dec = await zxLeitor(), esc = Math.min(1, 1800 / Math.max(w, h));
    for (const giro of [0, 90, 270]) {                                  // tenta a foto como veio e girada (código de barras na vertical)
      const c = document.createElement('canvas'), g = c.getContext('2d', { willReadFrequently: true }), W = Math.round(w * esc), H = Math.round(h * esc);
      c.width = giro ? H : W; c.height = giro ? W : H; g.translate(c.width / 2, c.height / 2); g.rotate(giro * Math.PI / 180); g.drawImage(bmp, -W / 2, -H / 2, W, H);
      const v = interpretar(dec(c)); if (v) return v;
    }
    return null;
  }

  // ---------- janela do leitor ----------
  let ui = null, ativa = null;
  function montar() {
    if (ui) return ui;
    const el = document.createElement('div'); el.className = 'scn'; el.hidden = true; el.setAttribute('role', 'dialog'); el.setAttribute('aria-modal', 'true'); el.setAttribute('aria-label', 'Ler código de barras');
    el.innerHTML = '<div class="scn-box"><div class="scn-topo"><strong class="scn-tit">Ler código de barras</strong><button type="button" class="scn-x" aria-label="Fechar">×</button></div>' +
      '<div class="scn-cena"><video playsinline muted></video><div class="scn-guia" aria-hidden="true"><i></i></div><div class="scn-msg" aria-live="polite"></div></div>' +
      '<div class="scn-acoes"><button type="button" data-a="luz" hidden><i class="fa-regular fa-lightbulb"></i> Lanterna</button>' +
      '<label class="scn-b"><i class="fa-solid fa-camera"></i> Foto<input type="file" accept="image/*" capture="environment" hidden></label>' +
      '<button type="button" data-a="digitar"><i class="fa-solid fa-keyboard"></i> Digitar</button></div>' +
      '<form class="scn-manual" hidden><input type="text" inputmode="text" autocomplete="off" placeholder="ISBN ou número do tombo" aria-label="ISBN ou tombo"><button type="submit">OK</button></form>' +
      '<p class="scn-dica">Deixe o código de barras na horizontal, com boa luz, dentro do quadro.</p></div>';
    document.body.appendChild(el);
    ui = { el, video: el.querySelector('video'), msg: el.querySelector('.scn-msg'), luz: el.querySelector('[data-a=luz]'), form: el.querySelector('.scn-manual'), tit: el.querySelector('.scn-tit') };
    el.querySelector('.scn-x').onclick = () => ativa?.fim(null);
    el.addEventListener('keydown', e => { if (e.key === 'Escape') { e.stopPropagation(); ativa?.fim(null); } });
    el.querySelector('input[type=file]').onchange = async e => {
      const f = e.target.files?.[0]; e.target.value = ''; if (!f || !ativa) return; ui.msg.textContent = 'Lendo a foto…';
      try { const v = await decodificarFoto(f); if (v && ativa) ativa.fim(v); else ui.msg.textContent = 'Não achei um código nessa foto. Chegue mais perto, com boa luz, e tente de novo.'; }
      catch (err) { ui.msg.textContent = err.message || 'Não consegui ler a foto.'; }
    };
    el.querySelector('[data-a=digitar]').onclick = () => { ui.form.hidden = !ui.form.hidden; if (!ui.form.hidden) ui.form.querySelector('input').focus(); };
    ui.form.onsubmit = e => { e.preventDefault(); const t = ui.form.querySelector('input').value.trim(); if (!t) return; const v = interpretar(t) || { codigo: t, tipo: 'texto' }; ativa?.fim(v); };
    return ui;
  }

  function ler(opts = {}) {
    if (ativa) return ativa.promessa;
    const u = montar(); let parar = false, stream = null, timer = null, ultimo = '', resolver;
    const promessa = new Promise(r => { resolver = r; });
    const fim = v => {
      if (parar) return; parar = true; clearTimeout(timer); stream?.getTracks().forEach(t => t.stop()); u.video.srcObject = null;
      u.el.hidden = true; document.body.classList.remove('scn-aberto'); ativa = null; if (v) bip(); resolver(v || null); anterior?.focus?.();
    };
    const anterior = document.activeElement;
    ativa = { fim, promessa };
    u.tit.textContent = opts.titulo || 'Ler código de barras'; u.msg.textContent = 'Iniciando a câmera…'; u.form.hidden = true; u.form.querySelector('input').value = ''; u.luz.hidden = true;
    u.el.hidden = false; document.body.classList.add('scn-aberto'); u.el.querySelector('.scn-x').focus();

    (async () => {
      if (!navigator.mediaDevices?.getUserMedia || !window.isSecureContext) { u.msg.textContent = 'A câmera ao vivo só funciona em página segura (https). Use “Foto” ou “Digitar”.'; return; }
      try { stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: { ideal: 'environment' }, width: { ideal: 1280 }, height: { ideal: 720 } }, audio: false }); }
      catch (e) { u.msg.textContent = (e && e.name === 'NotAllowedError') ? 'Permissão da câmera negada. Libere nas configurações do navegador ou use “Foto”.' : 'Não consegui abrir a câmera. Use “Foto” ou “Digitar”.'; return; }
      if (parar) { stream.getTracks().forEach(t => t.stop()); return; }
      u.video.srcObject = stream; try { await u.video.play(); } catch (_) {}
      const trilha = stream.getVideoTracks()[0], cap = trilha.getCapabilities?.() || {};
      try { if (cap.focusMode?.includes?.('continuous')) await trilha.applyConstraints({ advanced: [{ focusMode: 'continuous' }] }); } catch (_) {}
      if (cap.torch) { let on = false; u.luz.hidden = false; u.luz.onclick = async () => { on = !on; try { await trilha.applyConstraints({ advanced: [{ torch: on }] }); } catch (_) {} }; }
      u.msg.textContent = 'Aponte para o código de barras do livro';

      const det = await getDetector(); let dec = null, cv = null, cx = null;
      if (!det) { try { dec = await zxLeitor(); cv = document.createElement('canvas'); cx = cv.getContext('2d', { willReadFrequently: true }); } catch (e) { u.msg.textContent = (e.message || 'Leitura indisponível') + ' Use “Foto” ou “Digitar”.'; return; } }
      const passo = async () => {
        if (parar) return; let bruto = null;
        try {
          if (u.video.readyState >= 2 && u.video.videoWidth) {
            if (det) { const r = await det.detect(u.video); bruto = r[0]?.rawValue || null; }
            else { const w = u.video.videoWidth, h = u.video.videoHeight, sw = w * 0.9, sh = h * 0.55, esc = Math.min(1, 960 / sw); cv.width = Math.round(sw * esc); cv.height = Math.round(sh * esc); cx.drawImage(u.video, w * 0.05, h * 0.225, sw, sh, 0, 0, cv.width, cv.height); bruto = dec(cv); }
          }
        } catch (_) {}
        const v = bruto && interpretar(bruto);
        if (v) { if (v.checado || v.codigo === ultimo) return fim(v); ultimo = v.codigo; }     // sem dígito verificador: confirma lendo 2 vezes igual
        timer = setTimeout(passo, det ? 130 : 220);
      };
      passo();
    })();
    return promessa;
  }

  // ---------- botão dentro do campo ----------
  function anexar(input, aoLer, opts = {}) {
    if (!input || input.dataset.scn) return; input.dataset.scn = '1';
    const w = document.createElement('span'); w.className = 'scn-wrap'; input.parentNode.insertBefore(w, input); w.appendChild(input);
    const b = document.createElement('button'); b.type = 'button'; b.className = 'scn-abrir'; b.title = 'Ler código de barras pela câmera'; b.setAttribute('aria-label', 'Ler código de barras pela câmera');
    b.innerHTML = '<i class="fa-solid fa-barcode"></i>'; w.appendChild(b);
    b.onclick = async () => {
      const r = await ler({ titulo: opts.titulo }); if (!r) return;
      input.value = r.codigo; if (opts.evento !== false) input.dispatchEvent(new Event('input', { bubbles: true }));
      try { await aoLer?.(r.codigo, r); } catch (e) { console.warn('Scanner: erro ao tratar a leitura', e); }
    };
  }

  window.Scanner = { ler, anexar, achar, armazenado, chaves, aviso, interpretar, _ok13: ok13, _ok10: ok10, _para13: para13, _para10: para10 };
})();
