/*
 * planê.mob — caderno de marcenaria do AMBIENTE inteiro (todos os móveis do arquivo/projeto)
 *
 * Páginas:  01 planta-chave (cada módulo com a bolinha M01, M02…) + lista de mobiliário
 *           02 elevação do conjunto colorida, com os acabamentos
 *           03… as pranchas de cada módulo (as mesmas do relatório), numeradas em sequência
 * Edição:   clique em qualquer texto das pranchas para trocar; "+ nota" põe um texto onde clicar.
 *           Fica salvo no projeto (e neste navegador), sem precisar do SketchUp.
 *
 * dados: { moveis:[{ id, spec, pos:{x,y,z,dx,dy,dz,rot} }], projeto, escritorio, mapa, prancha, edicoes, notas }
 */
(function (root, factory) {
  var api = factory(root);
  if (typeof module === 'object' && module.exports) module.exports = api;
  else root.MarceCaderno = api;
})(typeof self !== 'undefined' ? self : this, function (root) {
  'use strict';
  function dep(n) { return root[n] || (typeof require === 'function' ? require('./' + { MarceEngine: 'engine', MarceRender: 'render', MarceRelatorio: 'report' }[n] + '.js') : null); }
  function esc(s) { return String(s === null || s === undefined ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;'); }
  function n1(v) { return Math.round(v * 10) / 10; }
  function cm(mm) { return String(Math.round(mm) / 10).replace('.', ','); }
  function m2(mm) { return (mm / 1000).toFixed(2).replace('.', ','); }

  // posição de cada móvel no ambiente: a do SketchUp, ou montada em sequência (fora do SketchUp)
  function posicionar(lista) {
    var temPos = lista.every(function (it) { return it.pos && isFinite(it.pos.x); });
    if (temPos) return lista;
    var xB = 0, xA = 0, xT = 0;
    lista.forEach(function (it) {
      var s = it.spec, alto = s.tipo === 'aereo', torre = s.H >= 1500 && !alto;
      var x = alto ? xA : (torre ? xT : xB);
      var z = alto ? (+s.elevacao || 1500) : (s.base && s.base.tipo === 'suspenso' ? (+s.elevacao || 0) : 0);
      it.pos = { x: x, y: Math.max(0, 650 - s.D), z: z, dx: s.L, dy: s.D, dz: s.H, auto: true }; // fundos na mesma parede
      if (alto) xA += s.L; else if (torre) xT += s.L; else xB += s.L;
    });
    // torres depois dos balcões, sem sobrepor
    var fim = Math.max(xB, xA);
    lista.forEach(function (it) { var s = it.spec; if (it.pos.auto && s.H >= 1500 && s.tipo !== 'aereo') it.pos.x += fim; });
    return lista;
  }

  function montarModelos(dados) {
    var E = dep('MarceEngine');
    var lista = (dados.moveis || []).filter(function (it) { return it && it.spec; }).map(function (it, k) {
      var spec = E.normalizar(JSON.parse(JSON.stringify(it.spec)));
      if (!spec.codigo) spec.codigo = 'M' + ('0' + (k + 1)).slice(-2);
      return { id: it.id, spec: spec, pos: it.pos ? Object.assign({}, it.pos) : null };
    }).sort(function (a, b) { return String(a.spec.codigo).localeCompare(String(b.spec.codigo)); });
    posicionar(lista);
    lista.forEach(function (it) { it.M = E.calcular(it.spec); });
    return lista;
  }

  // planta-chave: os móveis vistos de cima, cada um com a bolinha do código
  function plantaChave(lista, W, H, cor) {
    var x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    lista.forEach(function (it) { var p = it.pos; x0 = Math.min(x0, p.x); y0 = Math.min(y0, p.y); x1 = Math.max(x1, p.x + p.dx); y1 = Math.max(y1, p.y + Math.max(p.dy, 300)); });
    var mg = 420, wM = x1 - x0 + 2 * mg, hM = y1 - y0 + 2 * mg;
    var s = '<svg viewBox="0 0 ' + n1(wM) + ' ' + n1(hM) + '" width="' + n1(W) + 'mm" height="' + n1(Math.min(H, W * hM / wM)) + 'mm" preserveAspectRatio="xMidYMid meet" style="max-width:100%">';
    s += '<rect x="0" y="0" width="' + n1(wM) + '" height="' + n1(hM) + '" fill="none"/>';
    lista.forEach(function (it) {
      var p = it.pos, X = p.x - x0 + mg, Y = hM - (p.y - y0 + mg) - Math.max(p.dy, 300);
      var alto = it.spec.tipo === 'aereo';
      s += '<rect x="' + n1(X) + '" y="' + n1(Y) + '" width="' + n1(p.dx) + '" height="' + n1(Math.max(p.dy, 300)) + '" fill="' + (alto ? 'none' : '#f4efec') + '" stroke="#555" stroke-width="' + n1(wM / 500) + '"' + (alto ? ' stroke-dasharray="' + n1(wM / 120) + ' ' + n1(wM / 200) + '"' : '') + '/>';
      var r = Math.max(90, wM / 55), hR = Math.max(p.dy, 300), cx = X + p.dx / 2, cy = alto ? Y - r * 1.4 : Y + hR - r * 1.15;
      s += '<circle cx="' + n1(cx) + '" cy="' + n1(cy) + '" r="' + n1(r) + '" fill="' + cor + '"/><text x="' + n1(cx) + '" y="' + n1(cy + r * 0.36) + '" font-size="' + n1(r * 0.95) + '" font-weight="600" fill="#fff" text-anchor="middle" font-family="Poppins,sans-serif">' + esc(it.spec.codigo) + '</text>';
    });
    return s + '</svg>';
  }

  // elevação do conjunto: as frentes coloridas de todos os módulos, na posição real, com cotas
  function elevacao(lista, W, H, cor, corCota) {
    var R = dep('MarceRender');
    // só a parede principal (móveis sem giro); as outras paredes ficam na planta-chave
    var naParede = lista.filter(function (it) { return !it.pos.rot; });
    if (naParede.length) lista = naParede;
    var x0 = Infinity, x1 = -Infinity, zMax = 0;
    lista.forEach(function (it) { x0 = Math.min(x0, it.pos.x); x1 = Math.max(x1, it.pos.x + it.spec.L); zMax = Math.max(zMax, it.pos.z + it.spec.H + 60); });
    var mg = 450, wM = x1 - x0 + 2 * mg, hM = zMax + 2 * mg, fs = Math.max(55, wM / 70);
    var s = '<svg viewBox="0 0 ' + n1(wM) + ' ' + n1(hM) + '" width="' + n1(W) + 'mm" height="' + n1(Math.min(H, W * hM / wM)) + 'mm" style="max-width:100%">';
    function X(x) { return n1(x - x0 + mg); }
    function Y(z) { return n1(hM - mg - z); }
    s += '<line x1="' + n1(mg * 0.4) + '" y1="' + Y(0) + '" x2="' + n1(wM - mg * 0.4) + '" y2="' + Y(0) + '" stroke="#333" stroke-width="' + n1(fs / 6) + '"/>';
    lista.forEach(function (it) {
      var M = it.M, bx = it.pos.x, bz = it.pos.z, spec = it.spec;
      var ordem = { pedra: 0, caixa: 1, rodape: 1, frente: 3, ferragem: 4 };
      M.pecas.filter(function (p) { return p.y <= 30 && ordem[p.grupo] !== undefined && !p.conj || (p.grupo === 'frente' && p.meta); })
        .sort(function (a, b) { return (ordem[a.grupo] || 0) - (ordem[b.grupo] || 0); })
        .forEach(function (p) {
          var fill = p.grupo === 'frente' ? R.corMat(spec, p.mat) : (p.grupo === 'pedra' ? '#e4e1dc' : (p.grupo === 'ferragem' ? '#b9bec3' : R.cor.shade(R.corMat(spec, p.mat), 0.92)));
          s += '<rect x="' + X(bx + p.x) + '" y="' + Y(bz + p.z + p.dz) + '" width="' + n1(p.dx) + '" height="' + n1(p.dz) + '" fill="' + fill + '" stroke="' + R.cor.shade(fill, 0.55) + '" stroke-width="' + n1(fs / 14) + '"/>';
        });
      // contorno, código e cota da largura
      s += '<rect x="' + X(bx) + '" y="' + Y(bz + spec.H) + '" width="' + n1(spec.L) + '" height="' + n1(spec.H) + '" fill="none" stroke="#2b2b2b" stroke-width="' + n1(fs / 8) + '"/>';
      var cx = bx + spec.L / 2, r = fs * 0.9, cy = bz + spec.H + r * 1.8;
      s += '<circle cx="' + X(cx) + '" cy="' + Y(cy) + '" r="' + n1(r) + '" fill="' + cor + '"/><text x="' + X(cx) + '" y="' + n1(+Y(cy) + r * 0.36) + '" font-size="' + n1(r * 0.95) + '" font-weight="600" fill="#fff" text-anchor="middle">' + esc(spec.codigo) + '</text>';
      var yc = spec.tipo === 'aereo' ? bz + spec.H + r * 4 : -fs * 1.6;
      s += '<line x1="' + X(bx) + '" y1="' + Y(yc) + '" x2="' + X(bx + spec.L) + '" y2="' + Y(yc) + '" stroke="' + corCota + '" stroke-width="' + n1(fs / 12) + '"/>' +
        '<text x="' + X(cx) + '" y="' + n1(+Y(yc) - fs * 0.3) + '" font-size="' + n1(fs * 0.8) + '" fill="' + corCota + '" text-anchor="middle">' + cm(spec.L) + '</text>';
      // altura
      s += '<text x="' + n1(+X(bx + spec.L) + fs * 0.5) + '" y="' + Y(bz + spec.H / 2) + '" font-size="' + n1(fs * 0.7) + '" fill="' + corCota + '">' + cm(spec.H) + '</text>';
    });
    // cota total
    var yt = -fs * 3.6;
    s += '<line x1="' + X(x0) + '" y1="' + Y(yt) + '" x2="' + X(x1) + '" y2="' + Y(yt) + '" stroke="' + corCota + '" stroke-width="' + n1(fs / 12) + '"/><text x="' + X((x0 + x1) / 2) + '" y="' + n1(+Y(yt) - fs * 0.3) + '" font-size="' + n1(fs * 0.85) + '" font-weight="600" fill="' + corCota + '" text-anchor="middle">' + cm(x1 - x0) + '</text>';
    return s + '</svg>';
  }

  function amostra(m) {
    if (!m) return '';
    var img = m.tex ? '<img src="' + ((typeof self !== 'undefined' && self.MARCE_TEX_BASE) || '../texturas/catalogo/') + esc(m.tex) + '" alt="" onerror="this.remove()">' : '';
    return '<span class="sw-c" style="background:' + esc(m.cor || '#ccc') + '">' + img + '</span>';
  }

  // monta todas as folhas do caderno (HTML)
  function montarFolhas(dados, est) {
    var Rel = dep('MarceRelatorio'), E = dep('MarceEngine');
    var lista = montarModelos(dados);
    if (!lista.length) return '<p style="padding:40px">Nenhum móvel no projeto.</p>';
    var cor = est.corDestaque || '#a88a80', corCota = est.corCota || '#c0392b';
    var proj = est.projeto || {};
    var sel = est.modulos || {};
    var paginas = [], folhaDe = null, geo = null;
    // as pranchas de cada módulo (do relatório), juntas
    var mods = [];
    lista.forEach(function (it) {
      if (sel[it.spec.codigo] === false) return;
      var e2 = Object.assign({}, est, { soPaginas: true, codigo: it.spec.codigo, paginas: Object.assign({ corte: false, checklist: false, planta: false }, est.paginas || {}) });
      var r = Rel.montarPranchas({ spec: it.spec, imagens: (dados.imagens || {})[it.id] || null, projeto: proj, escritorio: est.escritorio || {} }, e2);
      if (!folhaDe) { folhaDe = r.folha; geo = r; }
      mods.push({ it: it, r: r });
    });
    if (!geo) { var r0 = Rel.montarPranchas({ spec: lista[0].spec, projeto: proj, escritorio: est.escritorio || {} }, Object.assign({}, est, { soPaginas: true })); folhaDe = r0.folha; geo = r0; }
    var k = geo.k, aW = geo.areaW, aH = geo.areaH;
    // 01 · planta-chave + lista de mobiliário
    var linhas = lista.map(function (it) {
      var s = it.spec, mt = s.materiais || {};
      return '<tr><td><span class="bol" style="background:' + cor + '">' + esc(s.codigo) + '</span></td><td>' + esc(s.nome) + '</td><td>' + m2(s.L) + ' × ' + m2(s.D) + ' × ' + m2(s.H) + '</td><td>' + amostra(mt.frente) + esc((mt.frente || {}).nome || '') + '</td><td>' + amostra(mt.caixa) + esc((mt.caixa || {}).nome || '') + '</td><td>' + it.M.resumo.portas + ' / ' + it.M.resumo.gavetas + '</td></tr>';
    }).join('');
    var plantaH = dados.mapa && dados.mapa.img ? Rel.mapaHtml(dados.mapa, aW * 0.54, aH * 0.8, false) : plantaChave(lista, aW * 0.54, aH * 0.8, cor);
    paginas.push({ s: 'chave', e: 0, nome: 'Planta-chave', c: '<p class="ey">caderno de marcenaria · planta-chave</p><div class="cd-chave"><figure class="vista"><div class="vw">' + plantaH + '<div class="tv"><span class="n">01</span><div><b>Planta-chave</b><small>sem escala · localização dos módulos</small></div></div></div></figure>' +
      '<div><h2>legenda de mobiliário</h2><table class="lista cd-lista"><thead><tr><th></th><th>módulo</th><th>L × P × A (m)</th><th>frentes</th><th>caixaria</th><th>portas / gav.</th></tr></thead><tbody>' + linhas + '</tbody></table>' +
      '<p class="nota">' + lista.length + ' módulo(s) · cada bolinha da planta e das pranchas indica o mesmo móvel. Conferir as medidas no local.</p></div></div>' });
    // 02 · elevação do conjunto + acabamentos
    var mats = {}; lista.forEach(function (it) { ['frente', 'frente2', 'caixa'].forEach(function (k2) { var m = (it.spec.materiais || {})[k2]; if (m && m.nome) mats[(m.marca || '') + m.nome] = m; }); });
    var acab = Object.keys(mats).map(function (k2) { var m = mats[k2]; return '<div class="cd-acab">' + amostra(m) + '<div><b>' + esc(m.nome) + '</b><small>' + esc(m.marca || '') + '</small></div></div>'; }).join('');
    paginas.push({ s: 'elevacao', e: 0, nome: 'Elevação do conjunto', c: '<p class="ey">caderno de marcenaria · elevação do conjunto</p><figure class="vista"><div class="vw">' + elevacao(lista, aW, aH * 0.74, cor, corCota) + '<div class="tv"><span class="n">02</span><div><b>Elevação do conjunto</b><small>sem escala · cotas em cm</small></div></div></div></figure><h2>acabamentos</h2><div class="cd-acabs">' + acab + '</div>' });
    var todas = paginas.concat([]);
    mods.forEach(function (md) { md.r.paginas.forEach(function (p) { todas.push(Object.assign({}, p, { nome: md.it.spec.codigo + ' · ' + md.it.spec.nome })); }); });
    var tot = todas.length, nomeProj = proj.obra || proj.cliente || 'Caderno de marcenaria';
    return todas.map(function (p, i) { return folhaDe(p, i + 1, tot, p.s === 'chave' || p.s === 'elevacao' ? nomeProj : p.nome).replace('<section class="folha"', '<section class="folha" data-pg="' + i + '"'); }).join('');
  }

  // aplica as edições de texto e as notas por cima das folhas
  function aplicarEdicoes(area, est) {
    var ed = est.edicoes || {}, notas = est.notasPag || {};
    Array.prototype.forEach.call(area.querySelectorAll('section.folha'), function (sec) {
      var pg = sec.getAttribute('data-pg');
      var txts = sec.querySelectorAll('text, .tv b, .tv small, h2, .ey, td, .nota');
      Array.prototype.forEach.call(txts, function (t, i) { t.setAttribute('data-ed', pg + ':' + i); var v = ed[pg + ':' + i]; if (v !== undefined) t.textContent = v; });
      (notas[pg] || []).forEach(function (nt, j) {
        var d = root.document.createElement('div');
        d.className = 'cd-nota'; d.setAttribute('data-nota', pg + ':' + j);
        d.style.left = nt.x + '%'; d.style.top = nt.y + '%'; d.textContent = nt.t;
        sec.appendChild(d);
      });
    });
  }

  var CSS_CAD = '.cd-chave{display:grid;grid-template-columns:56% minmax(0,1fr);gap:calc(5mm*var(--k));align-items:start}.cd-lista{width:100%;table-layout:fixed;font-size:.86em}.cd-lista td{vertical-align:middle;white-space:normal;overflow-wrap:anywhere}.cd-lista th:first-child,.cd-lista td:first-child{width:3.4em}.bol{display:inline-block;min-width:2.3em;padding:2px 6px;border-radius:99px;color:#fff;font-weight:600;font-size:.85em;text-align:center}' +
    '.sw-c{display:inline-block;width:1.4em;height:1.4em;border-radius:4px;vertical-align:middle;margin-right:5px;overflow:hidden;border:1px solid rgba(0,0,0,.15)}.sw-c img{width:100%;height:100%;object-fit:cover;display:block}' +
    '.cd-acabs{display:flex;flex-wrap:wrap;gap:calc(3mm*var(--k)) calc(6mm*var(--k))}.cd-acab{display:flex;align-items:center;gap:6px}.cd-acab .sw-c{width:2.4em;height:2.4em}.cd-acab small{display:block;color:var(--m)}' +
    'section.folha{position:relative}.cd-nota{position:absolute;transform:translate(-2px,-50%);background:#fff8c9;border:1px solid #d9c66a;border-radius:4px;padding:2px 6px;font-size:11px;max-width:60mm;z-index:3}' +
    'body.editando [data-ed]{cursor:text;outline:1px dashed transparent}body.editando [data-ed]:hover{outline-color:#d6b3ab;background:rgba(214,179,171,.15)}body.notando section.folha{cursor:crosshair}' +
    '.cd-barra{position:sticky;top:0;z-index:9;display:flex;flex-wrap:wrap;gap:6px 12px;align-items:center;padding:8px 14px;background:rgba(255,255,255,.96);border-bottom:1px solid #e3d9d4;font:12px Poppins,sans-serif}' +
    '.cd-barra b{font-weight:600;margin-right:6px}.cd-barra button{border:1px solid #e3d9d4;background:#fff;border-radius:99px;padding:4px 11px;font:600 11.5px Poppins,sans-serif;color:#3e4b57;cursor:pointer}.cd-barra button.ativo,.cd-barra .pri{background:#3e4b57;color:#fff;border-color:#3e4b57}' +
    '.cd-barra .grp{display:flex;gap:4px;align-items:center}.cd-barra .grp>span{color:#8b939a}.cd-mods label{display:inline-flex;gap:3px;align-items:center;margin-right:6px}' +
    '#cd-area{padding:18px;display:flex;flex-direction:column;align-items:center;gap:18px}@media print{.cd-barra{display:none}#cd-area{padding:0;gap:0;zoom:1!important}.cd-nota{border:none;background:none}}';

  // liga o caderno numa página (plugin, navegador ou site)
  function montar(dados, opcoes) {
    opcoes = opcoes || {};
    var doc = root.document, Rel = dep('MarceRelatorio');
    var chave = 'marce-caderno:' + String((dados.projeto || {}).obra || dados.arquivo || 'projeto');
    var salvo = {}; try { salvo = JSON.parse(root.localStorage.getItem(chave) || '{}'); } catch (e) { salvo = {}; }
    var escSalvo = {}; try { escSalvo = JSON.parse(root.localStorage.getItem('marce-editor-escritorio') || '{}'); } catch (e) { escSalvo = {}; }
    var est = Object.assign({ folha: 'A3', orientacao: 'paisagem', visual: 'marce', unidade: 'cm', corCota: '#c0392b', corPrincipal: '#3e4b57', corDestaque: '#a88a80' }, escSalvo.prancha || {}, dados.prancha || {}, salvo.prancha || {});
    est.escritorio = Object.assign({}, dados.escritorio || {}, escSalvo.escritorio || {});
    est.projeto = Object.assign({}, dados.projeto || {});
    est.edicoes = Object.assign({}, dados.edicoes || {}, salvo.edicoes || {});
    est.notasPag = Object.assign({}, dados.notas || {}, salvo.notas || {});
    est.modulos = Object.assign({}, salvo.modulos || {});
    var modo = '';
    var host = opcoes.alvo || doc.body;
    var lista = montarModelos(dados);
    host.innerHTML = '<style>' + Rel.CSS + CSS_CAD + '</style><style id="cd-pag"></style>' +
      '<div class="cd-barra"><b>caderno de marcenaria</b>' +
      '<span class="grp"><span>folha</span>' + ['A4', 'A3', 'A2', 'A1'].map(function (f) { return '<button data-cf="folha" data-v="' + f + '">' + f + '</button>'; }).join('') + '</span>' +
      '<span class="grp"><button data-cf="visual" data-v="marce">com cores</button><button data-cf="visual" data-v="neutro">neutro</button></span>' +
      '<span class="grp"><button data-ca="editar">editar textos</button><button data-ca="nota">+ nota</button><button data-ca="limpar">desfazer edições</button></span>' +
      '<span class="grp cd-mods"><span>módulos</span>' + lista.map(function (it) { return '<label><input type="checkbox" data-cm="' + esc(it.spec.codigo) + '"' + (est.modulos[it.spec.codigo] === false ? '' : ' checked') + '>' + esc(it.spec.codigo) + '</label>'; }).join('') + '</span>' +
      (opcoes.fechar ? '<button data-ca="fechar">voltar ao móvel</button>' : '') + '<button class="pri" data-ca="imprimir">imprimir / PDF</button><span id="cd-ok" style="color:#8b939a"></span></div>' +
      '<div id="cd-area"></div>';
    var area = host.querySelector('#cd-area');
    function salvar() {
      try { root.localStorage.setItem(chave, JSON.stringify({ prancha: { folha: est.folha, visual: est.visual }, edicoes: est.edicoes, notas: est.notasPag, modulos: est.modulos })); } catch (e) { /* sem armazenamento */ }
      if (opcoes.aoSalvar) opcoes.aoSalvar({ edicoes: est.edicoes, notas: est.notasPag, prancha: { folha: est.folha, visual: est.visual } });
      var ok = host.querySelector('#cd-ok'); if (ok) ok.textContent = 'salvo';
    }
    function desenhar() {
      var dim = Rel.dimFolha(est);
      host.querySelector('#cd-pag').textContent = '@page{size:' + dim[0] + 'mm ' + dim[1] + 'mm;margin:0}';
      doc.body.classList.toggle('neutro', est.visual === 'neutro');
      area.style.zoom = 1;
      area.innerHTML = montarFolhas(dados, est);
      aplicarEdicoes(area, est);
      try { Rel.afastarTextos(area); } catch (e) { /* cosmético */ }
      var px = dim[0] * 96 / 25.4, livre = (host.clientWidth || root.innerWidth) - 40;
      area.style.zoom = Math.min(1, livre / px);
      Array.prototype.forEach.call(host.querySelectorAll('[data-cf]'), function (b) { b.classList.toggle('ativo', String(est[b.getAttribute('data-cf')]) === b.getAttribute('data-v')); });
    }
    host.addEventListener('click', function (ev) {
      var b = ev.target.closest('[data-cf]');
      if (b) { est[b.getAttribute('data-cf')] = b.getAttribute('data-v'); desenhar(); salvar(); return; }
      var a = ev.target.closest('[data-ca]');
      if (a) {
        var ac = a.getAttribute('data-ca');
        if (ac === 'imprimir') root.print();
        if (ac === 'fechar' && opcoes.fechar) opcoes.fechar();
        if (ac === 'editar' || ac === 'nota') { modo = modo === ac ? '' : ac; doc.body.classList.toggle('editando', modo === 'editar'); doc.body.classList.toggle('notando', modo === 'nota'); host.querySelector('[data-ca=editar]').classList.toggle('ativo', modo === 'editar'); host.querySelector('[data-ca=nota]').classList.toggle('ativo', modo === 'nota'); }
        if (ac === 'limpar' && root.confirm('Desfazer todas as edições de texto e notas deste caderno?')) { est.edicoes = {}; est.notasPag = {}; desenhar(); salvar(); }
        return;
      }
      var nt = ev.target.closest('[data-nota]');
      if (nt && (modo === 'editar' || modo === 'nota')) {
        var pn = nt.getAttribute('data-nota').split(':'), atual = est.notasPag[pn[0]][+pn[1]];
        var novo = root.prompt('Editar nota (vazio apaga):', atual.t);
        if (novo === null) return;
        if (novo.trim()) atual.t = novo; else est.notasPag[pn[0]].splice(+pn[1], 1);
        desenhar(); salvar(); return;
      }
      if (modo === 'editar') {
        var t = ev.target.closest('[data-ed]');
        if (!t) return;
        var v = root.prompt('Editar texto:', t.textContent);
        if (v === null) return;
        est.edicoes[t.getAttribute('data-ed')] = v; t.textContent = v; salvar(); return;
      }
      if (modo === 'nota') {
        var sec = ev.target.closest('section.folha'); if (!sec) return;
        var rc = sec.getBoundingClientRect();
        var tx = root.prompt('Texto da nota:'); if (!tx) return;
        var pg = sec.getAttribute('data-pg');
        (est.notasPag[pg] = est.notasPag[pg] || []).push({ x: n1((ev.clientX - rc.left) / rc.width * 100), y: n1((ev.clientY - rc.top) / rc.height * 100), t: tx });
        desenhar(); salvar();
      }
    });
    host.addEventListener('change', function (ev) {
      var c = ev.target.getAttribute && ev.target.getAttribute('data-cm');
      if (c) { est.modulos[c] = ev.target.checked; desenhar(); salvar(); }
    });
    root.addEventListener('resize', function () { var dim = Rel.dimFolha(est); area.style.zoom = Math.min(1, ((host.clientWidth || root.innerWidth) - 40) / (dim[0] * 96 / 25.4)); });
    desenhar();
    return { redesenhar: desenhar };
  }

  return { montar: montar, montarFolhas: montarFolhas, montarModelos: montarModelos, plantaChave: plantaChave, elevacao: elevacao };
});
