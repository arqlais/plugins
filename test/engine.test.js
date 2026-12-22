// Testes do motor da planê.mob (node --test test/)
const test = require('node:test');
const assert = require('node:assert');
const E = require('../src/marce/ui/engine.js');
const N = require('../src/marce/ui/nesting.js');

const BIB_PUX = { id: 'b1', nome: 'Leo M13', marca: 'Leo', medidas: [3000, 40, 18], encaixe: 'esticar' };
const BIB_CORR = { id: 'b2', nome: 'telescópica 350 FGV', marca: 'FGV', medidas: [350, 45, 12.7], encaixe: 'esticar' };
const BIB_OCU = { id: 'b3', nome: 'invisível', medidas: [450, 40, 12], encaixe: 'esticar' };
const BIB_DOB = { id: 'b4', nome: 'reta', medidas: [100, 45, 18], encaixe: 'real' };

function cenarios() {
  const lista = [];
  Object.keys(E.TIPOS).forEach((t) => lista.push([t, E.specPadrao(t)]));
  { const g = E.specPadrao('gabinete'); g.colunas[1].secoes = [E.novaSecao('tulha')]; lista.push(['tulha gabinete', g]); }
  { const r = E.specPadrao('roupeiro'); r.colunas[0].secoes[0].interno = [{ tipo: 'gavetas', qtd: 2 }, { tipo: 'calceiro' }, { tipo: 'prateleiras' }]; lista.push(['calceiro roupeiro', r]); }
  { const r = E.specPadrao('roupeiro'); r.colunas[1].secoes[0].interno = [{ tipo: 'sapDesl', qtd: 3 }, { tipo: 'cabideiro', uso: 'medio' }]; r.rodaTeto = { ativo: true, altura: 150, recuo: 100 }; r.puxador.tipo = 'recorte'; r.puxador.recorte = 'triangulo'; lista.push(['sapateira deslizante + fechamento recuado', r]); }
  { const c = E.specPadrao('criado'); c.cantos = { ativo: true, raio: 20 }; lista.push(['criado com nicho', c]); }
  ['balcao', 'roupeiro', 'aereo'].forEach((tp) => { const s = E.specPadrao(tp); s.frentes.estilo = 'almofadada'; s.frentes.almofada = { grade: '2x2' }; s.frentes.raioCanto = 50; s.colunas[0].secoes[0].fechadura = true; lista.push(['almofadada arco fechadura ' + tp, s]); });
  { const s = E.specPadrao('aereo'); s.frentes.estilo = 'ripada'; Object.assign(s.frentes.ripa, { modelo: 'muxarabi', muxarabi: 'furado', furo: 'oblongo' }); s.puxador.tipo = 'recorte'; s.puxador.recorte = 'circulo'; lista.push(['muxarabi oblongo + cava redonda', s]); }
  ['balcao', 'roupeiro', 'aereo'].forEach((tp) => {
    ['canto', 'oval', 'quadrado', 'rasgo'].forEach((r) => { const s = E.specPadrao(tp); s.puxador.tipo = 'recorte'; s.puxador.recorte = r; lista.push(['recorte ' + r + ' ' + tp, s]); });
    ['roma', 'firenze'].forEach((c) => { const s = E.specPadrao(tp); s.frentes.estilo = 'ripada'; Object.assign(s.frentes.ripa, { modelo: 'canelado', canelado: c }); lista.push(['canelado ' + c + ' ' + tp, s]); });
  });
  ['balcao', 'roupeiro', 'aereo'].forEach((tp) => {
    const s = E.specPadrao(tp); s.frentes.estilo = 'ripada';
    Object.assign(s.frentes.ripa, { modelo: 'muxarabi', muxarabi: 'sobreposto', frenteMux: 'horizontal', espessura: 15, largura: 20, espaco: 30, difH: true, larguraH: 45, espacoH: 25 });
    lista.push(['muxarabi sobreposto grosso ' + tp, s]);
  });
  [['sobre', 'horizontal'], ['vazado', 'vertical'], ['vazado', 'horizontal'], ['muxarabi', 'vertical'], ['muxarabi', 'sobreposto'], ['muxarabi', 'furado']].forEach(([modelo, direcao]) => ['balcao', 'roupeiro', 'aereo'].forEach((tp) => {
    const s = E.specPadrao(tp); s.frentes.estilo = 'ripada'; Object.assign(s.frentes.ripa, { modelo, direcao, muxarabi: direcao === 'vertical' ? 'cruzado' : direcao, largura: 40, espaco: 20 }); lista.push(['ripado ' + modelo + ' ' + direcao + ' ' + tp, s]);
  }));
  Object.keys(E.COMPOSICOES).forEach((c) => { const s = E.specPadrao('personalizado'); s.composicao = c; s.colunas = E.autoColunas(s); lista.push(['comp:' + c, s]); });
  const v = E.specPadrao('balcao');
  v.L = 3087; v.D = 580; v.H = 776; v.base.tipo = 'suspenso'; v.cuba.ativa = true; v.cuba.centro = 900;
  v.colunas = E.autoColunas(v);
  v.colunas[0].secoes = [E.novaSecao('temperos')]; v.colunas[0].largura = 250;
  v.colunas[3].secoes = [E.novaSecao('gavetas', { itens: [{ tipo: 'interna' }, { tipo: 'gaveta' }, { tipo: 'gaveta' }] })];
  v.colunas[5].secoes = [E.novaSecao('lixeira', { baldes: 2 })];
  lista.push(['video', v]);
  const emb = E.specPadrao('aereo'); emb.frentes.montagem = 'embutida'; emb.puxador.tipo = 'alca'; lista.push(['embutida', emb]);
  const rt = E.specPadrao('roupeiro'); rt.rodaTeto.ativo = true; rt.base.tipo = 'pes'; rt.fundo.tipo = 'encaixado'; lista.push(['roda-teto', rt]);
  for (const est of ['ripada', 'moldura', 'vidro', 'palhinha']) for (const px of ['barra', 'botao', 'testeira', 'passante', 'cava']) {
    const a = E.specPadrao('aereo'); a.frentes.estilo = est; a.puxador.tipo = px; a.led.ativo = true; a.led.tipo = 'embutido';
    lista.push(['aereo:' + est + ':' + px, a]);
    const n = E.specPadrao('estante'); n.frentes.estilo = est; n.puxador.tipo = px; n.led.ativo = true; n.led.local = 'prateleiras'; n.led.tipo = 'sobreposto';
    lista.push(['estante-led:' + est + ':' + px, n]);
  }
  // móvel com todos os tipos de faixa, em todas as combinações de puxador/montagem/corrediça/fundo
  const tipos = Object.keys(E.TIPOS_SECAO).filter((t) => ['geladeira', 'lavaloucas', 'fogao'].indexOf(t) < 0);
  for (const pux of Object.keys(E.PUXADORES)) for (const mont of ['sobreposta', 'embutida']) for (const corr of ['telescopica', 'oculta']) for (const fundo of ['sobreposto', 'encaixado']) {
    const t = E.specPadrao('balcao');
    t.L = 4800; t.H = 2300; t.D = 600; t.topo = 'travessas'; t.puxador.tipo = pux; t.frentes.montagem = mont; t.gavetas.corredica = corr; t.fundo.tipo = fundo;
    t.colunas = [];
    for (let k = 0; k < tipos.length; k += 2) {
      t.colunas.push(E.novaColuna(400, [E.novaSecao(tipos[k], { altura: 900, itens: [{ tipo: 'interna' }, { tipo: 'gaveta' }] }), E.novaSecao(tipos[k + 1] || 'nicho', { itens: [{ tipo: 'gavetao' }, { tipo: 'gaveta' }, { tipo: 'gaveta' }] })]));
    }
    t.colunas.push(E.novaColuna(800, [E.novaSecao('geladeira', { altura: 1950 }), E.novaSecao('basculante', { prateleiras: 0, interior: 'vazio' })]));
    t.colunas.push(E.novaColuna(null, [E.novaSecao('gavetas', { itens: [{ tipo: 'interna' }, { tipo: 'gaveta' }, { tipo: 'gaveta' }] })]));
    lista.push(['tudo:' + pux + ':' + mont + ':' + corr + ':' + fundo, t]);
  }
  // ferragens da minha biblioteca (.skp): puxador, corrediças e dobradiça
  for (const corr of ['telescopica', 'oculta']) {
    const b = E.specPadrao('balcao');
    b.puxador = Object.assign(b.puxador, { tipo: 'meu', bib: BIB_PUX });
    b.gavetas = { corredica: corr, bibTelescopica: BIB_CORR, bibOculta: BIB_OCU };
    b.frentes.bibDobradica = BIB_DOB;
    lista.push(['biblioteca:' + corr, b]);
  }
  return lista;
}

test('todos os tipos e composições geram sem erro e com peças válidas', () => {
  for (const [nome, s] of cenarios()) {
    const m = E.calcular(s);
    assert.ok(m.ok, nome + ': ' + m.avisos.filter((a) => a.nivel === 'erro').map((a) => a.msg).join(' | '));
    assert.ok(m.pecas.length > 5, nome + ': poucas peças');
    for (const p of m.pecas) {
      assert.ok(p.dx > 0 && p.dy > 0 && p.dz > 0, nome + ': dimensão inválida em ' + p.nome);
      if (p.cortavel) assert.ok(p.corte.c >= p.corte.l || p.veio, nome + ': comprimento < largura sem veio em ' + p.nome);
    }
  }
});

test('frentes ficam dentro do comprimento e não se sobrepõem', () => {
  for (const [nome, s] of cenarios()) {
    const m = E.calcular(s);
    const fr = m.pecas.filter((p) => p.grupo === 'frente' && p.meta);
    for (const a of fr) {
      assert.ok(a.x >= -0.2 && a.x + a.dx <= s.L + 0.2, nome + ': frente fora');
      for (const b of fr) {
        if (a === b) continue;
        if (a.meta.tipo === 'correr' && b.meta.tipo === 'correr') continue; // folhas de correr se transpassam em planos diferentes
        const sobre = a.x < b.x + b.dx - 0.5 && b.x < a.x + a.dx - 0.5 && a.z < b.z + b.dz - 0.5 && b.z < a.z + a.dz - 0.5;
        assert.ok(!sobre, nome + ': frentes sobrepostas ' + a.id + ' ' + b.id);
      }
    }
  }
});

test('larguras das colunas somam o comprimento', () => {
  for (const [nome, s] of cenarios()) {
    const m = E.calcular(s);
    const soma = m.colunas.reduce((t, c) => t + c.larg, 0);
    assert.ok(Math.abs(soma - s.L) < 0.01, nome);
  }
});

test('caso do vídeo: conferência igual à referência', () => {
  const [, s] = cenarios().find((c) => c[0] === 'video');
  const m = E.calcular(s);
  const txt = m.avisos.map((a) => a.msg).join('\n');
  assert.match(txt, /Base com 308,7 cm passa do comprimento útil da chapa \(273 cm\): dividida em 2 peças com emenda sobre divisória/);
  assert.match(txt, /Sem chapa de cima: duas travessas/);
  assert.match(txt, /sem fundo, sem prateleira na altura do sifão/);
  assert.match(txt, /corrediça telescópica \(12,5 mm de cada lado\)/);
  assert.ok(!m.pecas.some((p) => p.grupo === 'fundo' && m.vaos.some((v) => v.cuba && p.x >= v.x0 && p.x + p.dx <= v.x1)), 'módulo da cuba sem fundo');
  assert.ok(m.conjuntos.some((c) => c.requer && /interna/i.test(c.nome)), 'gaveta interna depende do gavetão');
  const lix = m.elementos.find((e) => e.tipo === 'lixeira');
  assert.ok(lix && lix.baldes === 2 && lix.litros > 20);
});

test('dobradiças: reta na lateral externa, curva na divisória', () => {
  const s = E.specPadrao('aereo');
  const m = E.calcular(s);
  const portas = m.pecas.filter((p) => p.meta && p.meta.tipo === 'porta');
  const primeira = portas.reduce((a, b) => (a.x < b.x ? a : b));
  assert.strictEqual(primeira.meta.hinge, 'reta');
  assert.ok(portas.some((p) => p.meta.hinge === 'curva'));
});

test('divisórias "nenhuma" com 3+ portas é erro técnico', () => {
  const s = E.specPadrao('aereo'); s.divisorias = 'nenhuma';
  const m = E.calcular(s);
  assert.ok(!m.ok);
  s.divisorias = 'par';
  assert.ok(E.calcular(s).ok);
});

test('plano de corte coloca todas as peças que cabem', () => {
  const s = E.specPadrao('roupeiro');
  const m = E.calcular(s);
  const pecas = N.pecasDoModelo(m.pecas, s.materiais);
  const plano = N.otimizar(pecas, s.chapa);
  const colocadas = plano.reduce((t, g) => t + g.chapas.reduce((u, c) => u + c.itens.length, 0) + g.naoCabem.length, 0);
  assert.strictEqual(colocadas, pecas.length);
  for (const g of plano) for (const ch of g.chapas) for (const a of ch.itens) {
    assert.ok(a.x >= s.chapa.refilo - 0.01 && a.x + a.w <= s.chapa.comprimento - s.chapa.refilo + 0.01);
    for (const b of ch.itens) if (a !== b) assert.ok(!(a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h), 'sobreposição no plano');
  }
});

test('CSV com cabeçalho e números com vírgula', () => {
  const s = E.specPadrao('balcao');
  const csv = E.csvLista(E.listaDePecas(E.calcular(s).pecas, s.materiais));
  assert.ok(csv.startsWith('Nº;Peça;Qtd;Comprimento (mm)'));
  assert.ok(csv.split('\r\n').length > 10);
});

// ---------------------------------------------------------------- colisões
// Peças que atravessam outras piscam no SketchUp (faces coincidentes) e gavetas
// que batem em peças fixas não abrem. Exceções intencionais: encaixes em rasgo.
function sobrepoe(a, b, tol) {
  return a.x < b.x + b.dx - tol && b.x < a.x + a.dx - tol &&
         a.y < b.y + b.dy - tol && b.y < a.y + a.dy - tol &&
         a.z < b.z + b.dz - tol && b.z < a.z + a.dz - tol;
}
function permitido(a, b) {
  const n = [a.nome, b.nome].sort().join(' | ');
  const um = (re) => re.test(a.nome) || re.test(b.nome);
  if (um(/^Fundo gaveta/) && um(/gaveta|Contrafrente/i)) return true; // fundo da gaveta em rasgo
  if (um(/^Fundo$/) && a.grupo !== b.grupo && (um(/^Lateral|^Divisória|^Base|^Topo|^Travessa superior/))) return true; // fundo encaixado em rasgo
  if (um(/^Travessa da cava/) && um(/^Divisória/)) return true; // divisória entalhada para a travessa da cava
  if (um(/^Dobradiça \(caneco\)/) && um(/^Porta/)) return true;
  if (um(/^Puxador concha|^Perfil puxador vertical|^Cava vertical/) && um(/^Folha de correr/)) return true; // puxador embutido na folha
  if (um(/^Duto da coifa/) && um(/^Topo/)) return true; // duto passa pelo furo do topo
  if (um(/^Coifa embutida/) && um(/^Base|^Prateleira fixa/)) return true; // coifa entra no recorte da base (ou da prateleira fixa)
  if (um(/^Duto da coifa/) && um(/^Prateleira fixa/) && /duto da coifa/.test(a.obs + b.obs)) return true; // furo anotado na peça
  if (a.nome === 'Divisória da gaveta' && b.nome === 'Divisória da gaveta') return true; // meia-madeira no cruzamento
  if (a.nome === 'Ripa' && b.nome === 'Ripa' && /muxarabi/.test(a.obs + b.obs)) return true;
  if (um(/^Fechadura/) && um(/^Porta|^Frente/)) return true; // o cilindro atravessa a frente
  if (um(/^Canto arredondado/) && um(/^Topo|^Base|^Travessa superior/)) return true; // só a caixa envolvente: a curva fica dentro da espessura da lateral // muxarabi: meia-madeira no cruzamento
  // gaveta interna atrás de porta de correr: no uso, a folha é corrida antes de abrir a gaveta
  const folhaC = (p) => /^Folha de correr|^Quadro de alumínio da folha|\(folha de correr\)$|^Puxador concha|^Perfil puxador vertical|^Cava vertical/.test(p.nome);
  if ((folhaC(a) && b.conj && !folhaC(b)) || (folhaC(b) && a.conj && !folhaC(a))) return true;
  if (um(/^Quadro de alumínio da folha|folha de correr\)$/) && um(/^Trilho|^Guia inferior/)) return true;
  if (um(/^Folha de correr/) && um(/^Trilho|^Guia inferior/)) return true; // folha encaixada no trilho/guia
  if (/^Dobradiça .*\(caneco\)/.test(a.nome) && /^Porta/.test(b.nome)) return true;
  if (/^Dobradiça .*\(caneco\)/.test(b.nome) && /^Porta/.test(a.nome)) return true;
  // base da dobradiça presa na lateral: em vão com prateleira/calço na mesma altura, a peça leva rebaixo (ou a dobradiça muda de altura)
  if (um(/^Dobradiça.*\(base na lateral\)|^Dobradiça.*\(braço\)/) && um(/^Prateleira|^Calço|^Divisória interna|^Lateral gaveta|^Corrediça|^Tubo cabideiro|^Suporte do cabideiro/)) return true;
  if (/^Dobradiça /.test(a.nome) && a.biblio && /^Lateral|^Divisória|^Porta/.test(b.nome)) return true; // dobradiça do fabricante: caneco no furo e calço na lateral
  if (/^Dobradiça /.test(b.nome) && b.biblio && /^Lateral|^Divisória|^Porta/.test(a.nome)) return true;
  if (um(/^Perfil LED/) && um(/^Base|^Prateleira/)) return true; // perfil de LED embutido em rasgo // caneco embutido no furo de 35 mm da porta
  if (a.nome === 'Lamela da veneziana' && b.nome === 'Lamela da veneziana') return true; // lamelas a 45° se sobrepõem na caixa, não no perfil
  if (a.mat === 'aramado' && b.mat === 'aramado') return true; // arames soldados entre si
  if (/^Corrediça oculta/.test(a.nome) && /^Corrediça oculta/.test(b.nome) && a.vao === b.vao && a.secao === b.secao) return true; // trilho móvel corre sobre o fixo
  if (/^Corrediça telescópica/.test(a.nome) && /^Corrediça telescópica/.test(b.nome) && a.vao === b.vao && a.secao === b.secao) return true; // perfis encaixados um dentro do outro (seções em C que não se tocam)
  if (um(/^Pedra/)) return false;
  return false && n;
}
function caixas(m, abertos) {
  const cj = {};
  m.conjuntos.forEach((c) => { cj[c.id] = c; });
  const desloc = (p) => {
    let dy = 0, dx = 0, id = p.conj;
    while (id) { const c = cj[id]; if (c.tipo === 'corre') { if (c.eixo === 'x') dx += c.curso; else dy -= c.curso; } id = c.pai; }
    return [dx, dy];
  };
  return m.pecas.map((p) => {
    const giro = (() => { let id = p.conj; while (id) { if (cj[id].tipo === 'giro') return true; id = cj[id].pai; } return false; })();
    const d = abertos ? desloc(p) : [0, 0];
    return Object.assign({}, p, { x: p.x + d[0], y: p.y + d[1], giro });
  });
}

test('nenhuma peça atravessa outra (fechado)', () => {
  for (const [nome, s] of cenarios()) {
    const ps = caixas(E.calcular(s), false);
    for (let i = 0; i < ps.length; i++) for (let j = i + 1; j < ps.length; j++) {
      const a = ps[i], b = ps[j];
      if (sobrepoe(a, b, 0.6) && !permitido(a, b)) assert.fail(nome + ': ' + a.nome + ' (' + a.id + ') atravessa ' + b.nome + ' (' + b.id + ')');
    }
  }
});

test('gavetas e aramados abertos não batem em peças fixas', () => {
  for (const [nome, s] of cenarios()) {
    const m = E.calcular(s);
    const ab = caixas(m, true);
    const moveis = ab.filter((p) => p.conj && !p.giro);
    const fixas = ab.filter((p) => !p.conj);
    for (const a of moveis) for (const b of fixas) {
      if (b.grupo === 'pedra') continue; // tampo fica acima das frentes
      if (sobrepoe(a, b, 0.6) && !permitido(a, b)) assert.fail(nome + ': ' + a.nome + ' aberto bate em ' + b.nome);
    }
  }
});

test('com tudo aberto, nada que se move bate em outra peça que se move', () => {
  for (const [nome, s] of cenarios()) {
    const m = E.calcular(s);
    const ab = caixas(m, true);
    const cj = {}; m.conjuntos.forEach((c) => { cj[c.id] = c; });
    const raiz = (id) => { while (id && cj[id].pai) id = cj[id].pai; return id; };
    const moveis = ab.filter((p) => p.conj && !p.giro);
    for (let i = 0; i < moveis.length; i++) for (let j = i + 1; j < moveis.length; j++) {
      const a = moveis[i], b = moveis[j];
      if (raiz(a.conj) === raiz(b.conj)) continue;
      if (sobrepoe(a, b, 0.6) && !permitido(a, b)) assert.fail(nome + ': ' + a.nome + ' (aberto) bate em ' + b.nome + ' (aberto)');
    }
  }
});

test('corrediça telescópica: 3 perfis encaixados (fixo, intermediário que anda a metade, interno) e folga de 12,5 mm', () => {
  const s = E.specPadrao('gaveteiro');
  const m = E.calcular(s);
  const fixos = m.pecas.filter((p) => /perfil fixo/.test(p.nome));
  const meios = m.pecas.filter((p) => /perfil intermediário/.test(p.nome));
  const internos = m.pecas.filter((p) => /perfil interno/.test(p.nome));
  assert.ok(fixos.length > 0 && fixos.length === meios.length && fixos.length === internos.length);
  assert.ok(fixos.every((p) => !p.conj), 'perfil fixo não anda');
  const cj = {}; m.conjuntos.forEach((c) => { cj[c.id] = c; });
  assert.ok(internos.every((p) => p.conj && cj[p.conj].curso > 0), 'interno anda com a gaveta');
  assert.ok(meios.every((p) => cj[p.conj].segue && cj[p.conj].pai && Math.abs(cj[p.conj].curso + cj[cj[p.conj].pai].curso / 2) <= 1), 'intermediário anda a metade');
  const lat = m.pecas.filter((p) => p.nome === 'Lateral gaveta');
  const v = m.vaos[0];
  assert.ok(lat.some((p) => Math.abs(p.x - (v.il + 12.5)) < 0.01), 'caixa a 12,5 mm da lateral');
  // a seção dos 3 perfis de um lado não se cruza (pontos a cada 0,2 mm)
  const dentro = (pt, poly) => { let c = false; for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) { const [xi, yi] = poly[i], [xj, yj] = poly[j]; if ((yi > pt[1]) !== (yj > pt[1]) && pt[0] < ((xj - xi) * (pt[1] - yi)) / (yj - yi) + xi) c = !c; } return c; };
  const sec = (p) => p.forma.pts.map((q) => [p.x + q[0], p.z + q[1]]);
  const tri = [fixos[0], meios[0], internos[0]].map(sec);
  for (let x = v.il; x <= v.il + 12.5; x += 0.2) for (let z = fixos[0].z; z <= fixos[0].z + fixos[0].dz; z += 0.2) {
    const n = tri.filter((poly) => dentro([x + 0.05, z + 0.05], poly)).length;
    assert.ok(n <= 1, 'perfis se cruzam em x=' + x.toFixed(1) + ' z=' + z.toFixed(1));
  }
});

test('torre de geladeira: nicho sem base nem rodapé e folgas conferidas', () => {
  const s = E.specPadrao('personalizado'); s.L = 1600; s.D = 600; s.H = 2400; s.composicao = 'torre_geladeira'; s.colunas = E.autoColunas(s);
  const m = E.calcular(s);
  assert.ok(m.ok);
  const v = m.vaos[0];
  assert.ok(!m.pecas.some((p) => /^Base|^Rodapé|^Saia/.test(p.nome) && p.x < v.ir - 1 && p.x + p.dx > v.il + 1), 'nada embaixo da geladeira');
  const g = m.eletros.find((e) => e.tipo === 'Geladeira');
  assert.ok(g && g.folgaLateral >= 20 && g.folgaTopo >= 50);
  s.colunas[0].secoes[0].eletro.largura = 900;
  assert.ok(!E.calcular(s).ok, 'geladeira maior que o vão dá erro');
});

test('ferragens da minha biblioteca: viram peças com "biblio" no lugar das desenhadas', () => {
  for (const corr of ['telescopica', 'oculta']) {
    const b = cenarios().find((c) => c[0] === 'biblioteca:' + corr)[1];
    const m = E.calcular(b);
    assert.ok(m.ok, 'gera sem erro');
    const pux = m.pecas.filter((p) => p.biblio && /^Puxador/.test(p.nome));
    const cor = m.pecas.filter((p) => p.biblio && /^Corrediça/.test(p.nome));
    const dob = m.pecas.filter((p) => /^Dobradiça reta/.test(p.nome)); // desenho fixo com o nome do modelo
    assert.ok(pux.length > 0 && cor.length > 0 && dob.length > 0, corr + ': puxador, corrediça e dobradiça da biblioteca');
    assert.ok(!m.pecas.some((p) => /perfil (fixo|interno|intermediário)|trilho/.test(p.nome)), 'não desenha a corrediça genérica junto');
    pux.forEach((p) => { assert.strictEqual(p.biblio.longo, 'x'); assert.ok(p.dx <= 600); assert.strictEqual(p.dy, 40); });
    cor.forEach((p) => { assert.strictEqual(p.biblio.longo, 'y'); assert.ok(p.biblio.mover && p.biblio.mover.movel && p.biblio.mover.meio, 'corrediça do fabricante abre com a gaveta'); });
    assert.ok(m.conjuntos.some((c) => c.segue && c.curso < 0), 'perfil intermediário segue a gaveta voltando a metade');

    assert.ok(m.ferragens.some((f) => /Leo M13/.test(f.item)), 'lista de ferragens cita o puxador');
  }
  // sem modelo escolhido: volta para alça e avisa
  const s = E.specPadrao('balcao'); s.puxador.tipo = 'meu';
  const m2 = E.calcular(s);
  assert.ok(m2.pecas.some((p) => p.nome === 'Puxador alça'));
});

test('frente com tela (palhinha) e vidros: quadro de 70 mm, tela no rebaixo e item na lista', () => {
  const s = E.specPadrao('aereo'); s.frentes.estilo = 'palhinha'; s.materiais.tela = E.TELAS.rattan;
  const m = E.calcular(s);
  const telas = m.pecas.filter((p) => p.mat === 'tela');
  assert.ok(telas.length > 0, 'tem tela');
  assert.ok(m.pecas.some((p) => /montante/.test(p.nome) && p.dx === 70 && p.cortavel), 'montante de 70 mm vai para o plano de corte');
  assert.ok(m.ferragens.some((f) => /rattan/.test(f.item)), 'tela na lista');
  const v = E.specPadrao('aereo'); v.frentes.estilo = 'vidro'; v.frentes.vidro = 'fume';
  const mv = E.calcular(v);
  assert.ok(mv.pecas.some((p) => p.nome === 'Vidro fumê 4 mm'));
  assert.ok(mv.ferragens.some((f) => f.item === 'Vidro fumê 4 mm'));
});

test('porta-temperos e lixeira do fabricante (.skp): kit no vão, sem desenhar cestos nem corrediças genéricas', () => {
  const s = E.specPadrao('balcao');
  s.colunas[0].secoes = [E.novaSecao('temperos', { bib: { id: 'b9', nome: 'Kit temperos 200', marca: 'Masutti', medidas: [600, 450, 180], encaixe: 'real' } })];
  s.colunas[0].largura = 250;
  const m = E.calcular(s);
  const kit = m.pecas.filter((p) => p.biblio && /^Porta-temperos/.test(p.nome));
  assert.strictEqual(kit.length, 1);
  assert.strictEqual(kit[0].biblio.apoiar, 'z');
  assert.ok(!m.pecas.some((p) => p.col === 0 && /Borda do cesto|Cesto/.test(p.nome)), 'não desenha cestos genéricos');
  assert.ok(m.ferragens.some((f) => /Kit temperos 200 \(Masutti\)/.test(f.item)));
});

test('prateleiras nas alturas escolhidas, divisória interna e fundo da cuba com furo do sifão', () => {
  const s = E.specPadrao('balcao');
  s.colunas = [E.novaColuna(800, [E.novaSecao('portas', { prateleiras: 2, pratAlturas: [200, 450], divOn: true, divInterna: 300 })]), E.novaColuna(null, [E.novaSecao('portas', { prateleiras: 1 })])];
  s.cuba.ativa = true; s.cuba.centro = 1200; s.cuba.fundo = 'furo'; s.cuba.furo = 110; s.cuba.alturaFuro = 480;
  const m = E.calcular(s);
  const vm = m.vaos.filter((v) => v.colunas.some((c) => c.idx === 0))[0];
  const sm = vm.secoes[0];
  const prs = m.pecas.filter((p) => p.nome === 'Prateleira' && p.col === 0);
  assert.strictEqual(prs.length, 4, 'duas alturas × dois lados da divisória');
  const alts = [...new Set(prs.map((p) => Math.round(p.z + p.dz - sm.ib)))].sort((a, b) => a - b);
  assert.deepStrictEqual(alts, [200, 450]);
  assert.ok(m.pecas.some((p) => p.nome === 'Divisória interna' && p.col === 0));
  const fc = m.pecas.find((p) => p.nome === 'Fundo da cuba');
  assert.ok(fc && fc.furo && fc.furo.d === 110, 'fundo com furo');
  assert.ok(Math.abs(fc.z + fc.furo.z - 480) < 1, 'centro do furo a 480 mm');
  assert.ok(Math.abs(fc.x + fc.furo.x - 1200) < 1, 'no eixo da cuba');
});

test('portas de correr: duas folhas em planos diferentes, a da frente corre de lado sobre a de trás', () => {
  const s = E.specPadrao('roupeiro');
  s.colunas = [E.novaColuna(1600, [E.novaSecao('correr', { folhas: 2, prateleiras: 2 })])];
  s.L = 1600;
  const m = E.calcular(s);
  const folhas = m.pecas.filter((p) => p.nome === 'Folha de correr');
  assert.strictEqual(folhas.length, 2);
  assert.notStrictEqual(folhas[0].y, folhas[1].y, 'planos diferentes');
  const cjF = m.conjuntos.filter((c) => c.eixo === 'x' && c.tipo === 'corre');
  assert.strictEqual(cjF.length, 1, 'a folha da frente corre');
  assert.ok(cjF[0].curso < 0, 'corre para a esquerda');
  assert.ok(Math.abs(folhas[0].dx + folhas[1].dx - 30 - (folhas[1].x + folhas[1].dx - folhas[0].x)) < 1, 'transpasse de 30 mm');
  assert.ok(m.pecas.some((p) => /^Trilho superior/.test(p.nome)) && m.pecas.some((p) => /^Guia inferior/.test(p.nome)));
  assert.ok(m.ferragens.some((f) => /Kit porta de correr/.test(f.item)));
  const s3 = E.specPadrao('roupeiro'); s3.L = 2400; s3.colunas = [E.novaColuna(2400, [E.novaSecao('correr', { folhas: 3 })])];
  assert.strictEqual(E.calcular(s3).pecas.filter((p) => p.nome === 'Folha de correr').length, 3);
});

test('portas de correr em colunas vizinhas formam um só conjunto (folhas por cima das divisórias)', () => {
  const s = E.specPadrao('roupeiro');
  s.L = 2700; s.divisorias = 'cada';
  s.colunas = [0, 1, 2].map(() => E.novaColuna(null, [E.novaSecao('correr', { prateleiras: 3 })]));
  const m = E.calcular(s);
  const folhas = m.pecas.filter((p) => p.nome === 'Folha de correr');
  assert.strictEqual(folhas.length, 3, 'automático: 3 folhas para 2,70 m');
  const x0 = Math.min(...folhas.map((f) => f.x)), x1 = Math.max(...folhas.map((f) => f.x + f.dx));
  assert.ok(x0 <= 1 && x1 >= 2699, 'as folhas cobrem o móvel inteiro');
  assert.ok(m.pecas.filter((p) => /^Divisória/.test(p.nome) && p.grupo === 'caixa').length >= 2, 'divisórias continuam atrás');
  assert.strictEqual(m.pecas.filter((p) => /^Trilho superior/.test(p.nome)).length, 1, 'um trilho só, na largura toda');
});

test('interior por módulos: gavetas internas com calço, cabideiro na altura recomendada e prateleiras no que sobra', () => {
  const s = E.specPadrao('roupeiro');
  s.L = 1000; s.H = 2400;
  s.colunas = [E.novaColuna(null, [E.novaSecao('portas', { interno: [{ tipo: 'gavetas', qtd: 2 }, { tipo: 'cabideiro', uso: 'medio' }, { tipo: 'prateleiras' }] })])];
  const m = E.calcular(s);
  const mods = m.elementos.filter((e) => e.tipo === 'modulo').sort((a, b) => a.z0 - b.z0);
  assert.strictEqual(mods.length, 3);
  assert.ok(Math.abs(mods[0].z1 - mods[0].z0 - 340) < 1, 'duas gavetas de 17 cm');
  assert.ok(Math.abs(mods[1].z1 - mods[1].z0 - 1050) < 1, 'cabideiro médio 105 cm');
  assert.strictEqual(m.pecas.filter((p) => p.nome === 'Frente gaveta interna').length, 2);
  assert.strictEqual(m.pecas.filter((p) => p.nome === 'Calço da gaveta interna').length, 2);
  assert.ok(m.pecas.some((p) => /^Tubo cabideiro/.test(p.nome)));
  assert.strictEqual(m.pecas.filter((p) => p.nome === 'Prateleira fixa').length, 2, 'prateleira fixa entre os módulos');
  // cada combinação pronta gera sem erro e sem peça atravessando outra
  for (const k of Object.keys(E.INTERNOS_PRONTOS)) {
    const s2 = E.specPadrao('roupeiro'); s2.L = 900; s2.H = 2300;
    s2.colunas = [E.novaColuna(null, [E.novaSecao('portas', { interno: JSON.parse(JSON.stringify(E.INTERNOS_PRONTOS[k].mods)) })])];
    const m2 = E.calcular(s2);
    assert.ok(m2.ok, k + ' gera');
    const ps = caixas(m2, false);
    for (let i = 0; i < ps.length; i++) for (let j = i + 1; j < ps.length; j++) {
      if (sobrepoe(ps[i], ps[j], 0.6) && !permitido(ps[i], ps[j])) assert.fail(k + ': ' + ps[i].nome + ' atravessa ' + ps[j].nome);
    }
    const ab = caixas(m2, true);
    ab.filter((p) => p.conj && !p.giro).forEach((a) => ab.filter((b) => !b.conj).forEach((b) => { if (sobrepoe(a, b, 0.6) && !permitido(a, b)) assert.fail(k + ': ' + a.nome + ' aberto bate em ' + b.nome); }));
  }
});

test('mesclar o interno sem mudar as portas: divisória à direita "tirar" junta os vãos', () => {
  const s = E.specPadrao('roupeiro');
  s.L = 1800; s.divisorias = 'cada'; s.larguraMax = 600;
  s.colunas = [0, 1, 2].map(() => E.novaColuna(null, [E.novaSecao('portas', { prateleiras: 3 })]));
  const antes = E.calcular(s);
  s.colunas[0].divisoria = 'unir';
  const depois = E.calcular(s);
  assert.strictEqual(depois.vaos.length, antes.vaos.length - 1, 'um vão a menos');
  assert.strictEqual(depois.pecas.filter((p) => p.meta && p.meta.tipo === 'porta').length, antes.pecas.filter((p) => p.meta && p.meta.tipo === 'porta').length, 'mesmas portas');
  s.divisorias = 'nenhuma'; s.colunas[0].divisoria = 'auto'; s.colunas[1].divisoria = 'manter';
  assert.strictEqual(E.calcular(s).vaos.length, 2, '"manter" segura a divisória mesmo sem divisórias no resto');
});

test('folhas de correr personalizadas: espelho e vidro em quadro de alumínio, puxador perfil, sem peça atravessando', () => {
  for (const pux of ['concha', 'perfil', 'cava', 'nenhum']) {
    const s = E.specPadrao('roupeiro'); s.L = 2700; s.H = 2500;
    s.colunas = [0, 1, 2].map(() => E.novaColuna(null, [E.novaSecao('correr', { puxCorrer: pux, acabCorrer: 'mdf', folhasCfg: [{ acab: 'espelho' }, { acab: 'vidro' }, {}], vidroCorrer: 'bronze', interno: [{ tipo: 'gavetas', qtd: 3 }, { tipo: 'cabideiro', uso: 'medio' }, { tipo: 'prateleiras' }] })]));
    const m = E.calcular(s);
    assert.ok(m.pecas.some((p) => p.mat === 'vidro_espelho'), 'folha de espelho');
    assert.ok(m.pecas.some((p) => p.mat === 'vidro_bronze'), 'folha de vidro bronze');
    assert.ok(m.pecas.filter((p) => p.nome === 'Quadro de alumínio da folha').length === 8, 'quadro nas duas folhas de vidro');
    assert.ok(m.pecas.some((p) => p.nome === 'Folha de correr'), 'terceira folha em MDF');
    assert.ok(m.ferragens.some((f) => /bronze/i.test(f.item)) && m.ferragens.some((f) => /Espelho/.test(f.item)));
    const ps = caixas(m, false);
    for (let i = 0; i < ps.length; i++) for (let j = i + 1; j < ps.length; j++) if (sobrepoe(ps[i], ps[j], 0.6) && !permitido(ps[i], ps[j])) assert.fail(pux + ': ' + ps[i].nome + ' atravessa ' + ps[j].nome);
    const ab = caixas(m, true);
    const mov = ab.filter((p) => p.conj && !p.giro);
    mov.forEach((a) => ab.filter((b) => !b.conj).forEach((b) => { if (sobrepoe(a, b, 0.6) && !permitido(a, b)) assert.fail(pux + ': ' + a.nome + ' aberto bate em ' + b.nome); }));
  }
});

test('cantos frontais arredondados: peça curva no canto, frentes começam depois dela, sem invadir o vão', () => {
  for (const tipo of ['criado', 'balcao', 'roupeiro']) {
    const s = E.specPadrao(tipo); s.cantos = { ativo: true, raio: 50 }; s.pedra.ativa = tipo === 'balcao'; s.pedra.cantos = true;
    const m = E.calcular(s);
    const cantos = m.pecas.filter((p) => /^Canto arredondado/.test(p.nome));
    assert.strictEqual(cantos.length, 2, tipo + ': dois cantos');
    cantos.forEach((c) => assert.strictEqual(c.forma.plano, 'xy'));
    const fr = m.pecas.filter((p) => p.grupo === 'frente' && p.meta);
    assert.ok(Math.min(...fr.map((f) => f.x)) >= 49, tipo + ': frentes começam depois do canto');
    assert.ok(Math.max(...fr.map((f) => f.x + f.dx)) <= s.L - 49, tipo + ': e terminam antes do outro canto');
    const ps = caixas(m, false);
    for (let i = 0; i < ps.length; i++) for (let j = i + 1; j < ps.length; j++) if (sobrepoe(ps[i], ps[j], 0.6) && !permitido(ps[i], ps[j])) {
      const a = ps[i], b = ps[j];
      if (/^Canto arredondado/.test(a.nome) || /^Canto arredondado/.test(b.nome)) {
        // a caixa da peça curva é maior que a curva: confere pelo polígono (a curva só entra no lugar da lateral)
        const c = /^Canto arredondado/.test(a.nome) ? a : b, o = c === a ? b : a;
        const dentroVao = c.forma.pts.some((q) => { const x = c.x + q[0], y = c.y + q[1]; return x > o.x + 0.6 && x < o.x + o.dx - 0.6 && y > o.y + 0.6 && y < o.y + o.dy - 0.6; });
        if (dentroVao && o.grupo !== 'pedra' && !/^Base|^Rodapé/.test(o.nome)) assert.fail(tipo + ': canto invade ' + o.nome);
        continue;
      }
      assert.fail(tipo + ': ' + a.nome + ' atravessa ' + b.nome);
    }
    if (s.pedra.ativa) assert.ok(m.pecas.find((p) => p.grupo === 'pedra').forma, 'pedra com cantos arredondados');
  }
});

test('puxador vertical das portas altas no centro a 110 cm do piso (ou na altura escolhida)', () => {
  const s = E.specPadrao('roupeiro'); s.puxador.tipo = 'barra'; s.puxador.posicao = 'lateral';
  const m = E.calcular(s);
  const px = m.pecas.filter((p) => p.nome === 'Puxador barra' && p.z < 1800); // portas altas (o maleiro de cima tem portas baixas)
  assert.ok(px.length > 0);
  // portas altas (> 1,5 m): centro a 110 cm; portas baixas (maleiro, porta sobre gavetas) seguem o meio da porta
  const altas = m.pecas.filter((p) => p.meta && p.meta.tipo === 'porta' && p.dz > 1500);
  const naAlta = (lista) => lista.filter((p) => altas.some((a) => p.x >= a.x - 1 && p.x + p.dx <= a.x + a.dx + 1 && p.z >= a.z && p.z + p.dz <= a.z + a.dz));
  assert.ok(naAlta(px).length > 0);
  naAlta(px).forEach((p) => assert.ok(Math.abs(p.z + p.dz / 2 - 1100) < 2, 'centro a 110 cm: ' + (p.z + p.dz / 2)));
  s.puxador.alturaPiso = 1000;
  naAlta(E.calcular(s).pecas.filter((p) => p.nome === 'Puxador barra')).forEach((p) => assert.ok(Math.abs(p.z + p.dz / 2 - 1000) < 2));
});

test('mesclar colunas com maleiro: as faixas iguais ficam, o vão vira um só e cada faixa tem porta par', () => {
  const s = E.specPadrao('roupeiro'); s.divisorias = 'cada'; s.larguraMax = 600;
  s.colunas = [0, 1].map(() => E.novaColuna(600, [E.novaSecao('portas', { prateleiras: 3, portas: 1 }), E.novaSecao('portas', { altura: 400, prateleiras: 0, portas: 1 })]));
  s.L = 1200;
  const antes = E.calcular(s);
  s.colunas[0].divisoria = 'unir';
  const m = E.calcular(s);
  assert.strictEqual(m.vaos.length, antes.vaos.length - 1, 'vão único');
  assert.strictEqual(m.vaos[0].secoes.length, 2, 'maleiro continua');
  const portas = m.pecas.filter((p) => p.meta && p.meta.tipo === 'porta');
  assert.strictEqual(portas.length, 4, 'porta par embaixo e em cima');
  ['esq', 'dir'].forEach((l) => assert.strictEqual(portas.filter((p) => p.meta.dobradica === l).length, 2));
  assert.ok(!m.resumo.erros, 'sem erro técnico');
});

test('auditoria: folga da corrediça vem do modelo e dobradiças contam peso e largura', () => {
  const s = E.specPadrao('balcao');
  s.gavetas = { corredica: 'telescopica', bibTelescopica: { id: 'x', nome: 'FGV', medidas: [350, 45, 12.7], encaixe: 'esticar', folga: 12.7 } };
  const m = E.calcular(s);
  const lat = m.pecas.filter((p) => p.nome === 'Lateral gaveta').sort((a, b) => a.x - b.x);
  const vm = m.vaos.find((v) => v.colunas.some((c) => c.idx === lat[0].col));
  assert.ok(Math.abs(lat[0].x - (vm.il + 12.7)) < 0.2, 'caixa da gaveta a 12,7 mm da lateral (folga do modelo)');
  const s2 = E.specPadrao('roupeiro'); s2.frentes.estilo = 'vidro';
  const leve = E.calcular(E.specPadrao('roupeiro')).pecas.filter((p) => p.meta && p.meta.tipo === 'porta' && p.dz > 1800)[0];
  assert.ok(leve.meta.nDobradicas >= 4, 'porta alta: 4 ou mais');
  const s3 = E.specPadrao('balcao'); s3.colunas = [E.novaColuna(700, [E.novaSecao('portas', { portas: 1 })])]; s3.L = 700; s3.larguraMax = 800;
  const larga = E.calcular(s3).pecas.filter((p) => p.meta && p.meta.tipo === 'porta')[0];
  assert.strictEqual(larga.meta.nDobradicas, 3, 'porta de 70 cm x 78 cm: 3 dobradiças (largura)');
});

test('lote: frentes em duas cores, LED sob a bancada, cavas, organizador de gaveta e coifa', () => {
  const s = E.specPadrao('balcao');
  s.materiais.frente2 = { id: 'x', nome: 'Azul', marca: 'Genérico', cor: '#233a5e', veio: false };
  s.colunas[0].secoes[0].frente2 = '1';
  s.led.ativo = true; s.led.local = 'bancada';
  s.puxador.tipo = 'cava'; s.puxador.cavaTipo = 'reta';
  const ig = s.colunas.find((c) => c.secoes.some((x) => x.tipo === 'gavetas'));
  ig.secoes.find((x) => x.tipo === 'gavetas').itens[0].org = 'grade';
  const m = E.calcular(s);
  assert.ok(m.pecas.some((p) => p.mat === 'frente2' && p.col === 0), 'segunda cor na faixa escolhida');
  assert.ok(m.pecas.some((p) => p.mat === 'frente' && p.col !== 0 && p.grupo === 'frente'), 'outras faixas na cor principal');
  assert.ok(m.pecas.some((p) => p.nome === 'Perfil LED' && p.y < 0), 'LED sob a bancada, no plano das frentes');
  assert.ok(m.pecas.filter((p) => p.nome === 'Divisória da gaveta').length === 4, 'grade 3 × 3');
  assert.ok(m.pecas.some((p) => p.forma && p.forma.cava && p.forma.pts.length === 6), 'cava reta (rasgo)');
  const ps = caixas(m, false);
  for (let i = 0; i < ps.length; i++) for (let j = i + 1; j < ps.length; j++) if (sobrepoe(ps[i], ps[j], 0.6) && !permitido(ps[i], ps[j])) assert.fail(ps[i].nome + ' atravessa ' + ps[j].nome);
  const a = E.specPadrao('aereo'); a.topo = 'chapa';
  a.colunas = [E.novaColuna(900, [E.novaSecao('coifa')])]; a.L = 900;
  const ma = E.calcular(a);
  assert.ok(ma.pecas.some((p) => p.nome === 'Coifa embutida'));
  assert.ok(ma.pecas.some((p) => /^Duto da coifa/.test(p.nome)));
  assert.ok(ma.pecas.some((p) => /^Topo/.test(p.nome) && p.furo && p.furo.eixo === 'z'), 'furo no topo');
  assert.ok(ma.pecas.filter((p) => p.meta && p.meta.tipo === 'porta').length === 2, 'duas portas');
  const pa = caixas(ma, false);
  for (let i = 0; i < pa.length; i++) for (let j = i + 1; j < pa.length; j++) if (sobrepoe(pa[i], pa[j], 0.6) && !permitido(pa[i], pa[j])) assert.fail('coifa: ' + pa[i].nome + ' atravessa ' + pa[j].nome);
});

test('canto cego em L: porta só na parte visível, dobradiça do lado oposto e espaçador', () => {
  const s = E.specPadrao('balcao'); s.L = 2400;
  s.colunas = E.autoColunas(s);
  const ult = s.colunas.length - 1;
  s.colunas[ult].largura = 950; s.colunas[ult].canto = 'dir';
  s.colunas[ult].secoes = [E.novaSecao('portas', { prateleiras: 1 })];
  const m = E.calcular(s);
  const pc = m.pecas.filter((p) => p.meta && p.meta.tipo === 'porta' && p.col === ult);
  assert.strictEqual(pc.length, 1, 'uma porta no canto');
  assert.strictEqual(pc[0].meta.dobradica, 'esq', 'dobradiça longe do canto');
  assert.ok(pc[0].x + pc[0].dx < s.L - 550, 'parte escondida sem porta');
  assert.ok(m.pecas.some((p) => p.nome === 'Espaçador do canto'));
  assert.ok(m.ferragens.some((f) => /165°/.test(f.item)));
  const ps = caixas(m, false);
  for (let i = 0; i < ps.length; i++) for (let j = i + 1; j < ps.length; j++) if (sobrepoe(ps[i], ps[j], 0.6) && !permitido(ps[i], ps[j])) assert.fail(ps[i].nome + ' atravessa ' + ps[j].nome);
});

test('tipo de frente por faixa: uma coluna de vidro no meio de portas com moldura', () => {
  const s = E.specPadrao('roupeiro'); s.frentes.estilo = 'moldura'; s.frentes.vidro = 'fume';
  s.colunas[1].secoes.forEach((x) => { x.estilo = 'vidro'; });
  const m = E.calcular(s);
  assert.ok(m.pecas.some((p) => p.nome === 'Vidro fumê 4 mm' && p.col === 1), 'porta de vidro na coluna 2');
  assert.ok(!m.pecas.some((p) => p.nome === 'Vidro fumê 4 mm' && p.col !== 1), 'só nela');
  assert.ok(m.pecas.some((p) => p.nome === 'Moldura da frente' && p.col === 0), 'as outras com moldura');
  const ps = caixas(m, false);
  for (let i = 0; i < ps.length; i++) for (let j = i + 1; j < ps.length; j++) if (sobrepoe(ps[i], ps[j], 0.6) && !permitido(ps[i], ps[j])) assert.fail(ps[i].nome + ' atravessa ' + ps[j].nome);
});

// portas abertas de verdade (giradas): nenhuma porta bate em outra porta nem em gaveta aberta
function caixaGirada(p, cj) {
  const mapa = {}; cj.forEach((c) => { mapa[c.id] = c; });
  const pts = [];
  for (const x of [p.x, p.x + p.dx]) for (const y of [p.y, p.y + p.dy]) for (const z of [p.z, p.z + p.dz]) {
    let q = [x, y, z], id = p.conj;
    while (id) {
      const c = mapa[id];
      if (c.tipo === 'corre') q = c.eixo === 'x' ? [q[0] + c.curso, q[1], q[2]] : [q[0], q[1] - c.curso, q[2]];
      else if (c.tipo === 'giro') {
        const a = c.angulo * Math.PI / 180, ca = Math.cos(a), sa = Math.sin(a), pv = [c.pivot.x, c.pivot.y, c.pivot.z], r = [q[0] - pv[0], q[1] - pv[1], q[2] - pv[2]];
        q = c.eixo === 'z' ? [pv[0] + r[0] * ca - r[1] * sa, pv[1] + r[0] * sa + r[1] * ca, q[2]] : [q[0], pv[1] + r[1] * ca - r[2] * sa, pv[2] + r[1] * sa + r[2] * ca];
      }
      id = c.pai;
    }
    pts.push(q);
  }
  const mn = [0, 1, 2].map((k) => Math.min(...pts.map((q) => q[k]))), mx = [0, 1, 2].map((k) => Math.max(...pts.map((q) => q[k])));
  return { nome: p.nome, conj: p.conj, x: mn[0], y: mn[1], z: mn[2], dx: mx[0] - mn[0], dy: mx[1] - mn[1], dz: mx[2] - mn[2] };
}
test('portas abertas não batem umas nas outras nem nas gavetas abertas', () => {
  const casos = [['roupeiro', E.specPadrao('roupeiro')], ['balcao', E.specPadrao('balcao')], ['aereo', E.specPadrao('aereo')]];
  const r2 = E.specPadrao('roupeiro'); r2.frentes.anguloDobradica = 170; casos.push(['roupeiro 170°', r2]);
  for (const [nome, s] of casos) {
    const m = E.calcular(s);
    const raiz = (id) => { const mp = {}; m.conjuntos.forEach((c) => { mp[c.id] = c; }); while (id && mp[id].pai) id = mp[id].pai; return id; };
    const portas = m.pecas.filter((p) => p.meta && p.meta.tipo === 'porta').map((p) => caixaGirada(p, m.conjuntos));
    const gavetas = m.pecas.filter((p) => /^Frente gaveta|^Lateral gaveta/.test(p.nome)).map((p) => caixaGirada(p, m.conjuntos));
    for (let i = 0; i < portas.length; i++) {
      for (let j = i + 1; j < portas.length; j++) if (sobrepoe(portas[i], portas[j], 0.6)) assert.fail(nome + ': duas portas abertas se cruzam');
      for (const g of gavetas) if (raiz(g.conj) !== raiz(portas[i].conj) && sobrepoe(portas[i], g, 0.6)) assert.fail(nome + ': porta aberta bate em ' + g.nome + ' aberta');
    }
  }
});

test('dobradiça: base fixa na lateral (não abre junto), caneco na porta; cabideiro com suportes nas laterais', () => {
  const m = E.calcular(E.specPadrao('roupeiro'));
  const bases = m.pecas.filter((p) => /\(base na lateral\)/.test(p.nome));
  const canecos = m.pecas.filter((p) => /\(caneco\)/.test(p.nome));
  assert.ok(bases.length > 0 && bases.length === canecos.length, 'uma base para cada caneco');
  bases.forEach((b) => assert.ok(!b.conj, 'base não se move com a porta'));
  canecos.forEach((c) => assert.ok(c.conj, 'caneco vai com a porta'));
  const vaos = m.vaos;
  bases.forEach((b) => assert.ok(vaos.some((v) => Math.abs(b.x - v.il) < 0.6 || Math.abs(b.x + b.dx - v.ir) < 0.6), 'base encostada na face da lateral/divisória'));
  const tubos = m.pecas.filter((p) => /^Tubo cabideiro/.test(p.nome));
  assert.ok(tubos.length > 0);
  tubos.forEach((tb) => {
    const sup = m.pecas.filter((p) => p.nome === 'Suporte do cabideiro' && Math.abs(p.z + p.dz / 2 - (tb.z + tb.dz / 2)) < 20 && p.col === tb.col);
    assert.strictEqual(sup.length, 2, 'dois suportes por tubo');
  });
});

test('vãos de eletros: lava-louças e fogão até o piso sem base, cooktop, depurador', () => {
  const s = E.specPadrao('balcao'); s.L = 2400;
  s.colunas = [E.novaColuna(646, [E.novaSecao('lavaloucas', { tamanho: '60' })]), E.novaColuna(816, [E.novaSecao('fogao', { tamanho: '76' })]), E.novaColuna(null, [E.novaSecao('gavetas', { cooktop: true })])];
  const m = E.calcular(s);
  assert.ok(!m.resumo.erros, 'sem erro');
  assert.ok(m.eletros.some((x) => /Lava-louças 60/.test(x.tipo)) && m.eletros.some((x) => /Fogão de encaixe 5/.test(x.tipo)) && m.eletros.some((x) => x.tipo === 'Cooktop'));
  const vLL = m.vaos.find((v) => v.colunas.some((c) => c.idx === 0));
  assert.ok(!m.pecas.some((p) => /^Base/.test(p.nome) && p.x < vLL.ir - 1 && p.x + p.dx > vLL.il + 1), 'sem base no vão do lava-louças');
  assert.ok(!m.pecas.some((p) => p.meta && p.col <= 1), 'sem frente nos vãos de eletro');
  const a = E.specPadrao('aereo'); a.L = 900; a.colunas = [E.novaColuna(900, [E.novaSecao('coifa', { coifa: { tipo: 'depurador', largura: 600, profundidade: 280 } })])];
  const ma = E.calcular(a);
  assert.ok(ma.pecas.some((p) => p.nome === 'Coifa embutida') && !ma.pecas.some((p) => /^Duto/.test(p.nome)), 'depurador sem duto');
});

test('dicas da marcenaria: divisória dupla ao lado de gavetas, cuba sem fundo com travessa, gaveta e porta-temperos inviáveis', () => {
  const s = E.specPadrao('balcao');
  const m = E.calcular(s);
  const duplas = m.pecas.filter((p) => p.nome === 'Divisória (2ª chapa)');
  assert.ok(duplas.length > 0, 'divisória dupla entre gavetas e portas');
  assert.ok(m.pecas.some((p) => p.nome === 'Contrafrente') && m.pecas.some((p) => p.nome === 'Frente gaveta'), 'gaveta com frente visível e contrafrente');
  assert.ok(m.pecas.filter((p) => p.nome === 'Contrafrente').every((p) => p.mat === 'gaveta'), 'caixa da gaveta no MDF da gaveta (branco), não no de cor');
  const c = E.specPadrao('balcao'); c.cuba.ativa = true; c.cuba.centro = 900;
  const mc = E.calcular(c);
  const vc = mc.vaos.find((v) => v.cuba);
  assert.ok(!mc.pecas.some((p) => p.grupo === 'fundo' && p.x < vc.ir && p.x + p.dx > vc.il), 'sem fundo sob a pia');
  assert.ok(mc.pecas.some((p) => p.nome === 'Travessa de fundo' && p.vao === vc.idx), 'travessa estrutural no lugar do fundo');
  const g = E.specPadrao('balcao'); g.colunas = [E.novaColuna(250, [E.novaSecao('gavetas')]), E.novaColuna(null, [E.novaSecao('portas')])];
  assert.ok(E.calcular(g).avisos.some((a) => a.nivel === 'erro' && /largura útil/.test(a.msg)), 'gaveta estreita demais vira erro');
  const t = E.specPadrao('balcao'); t.colunas = [E.novaColuna(160, [E.novaSecao('temperos')]), E.novaColuna(null, [E.novaSecao('portas')])];
  assert.ok(E.calcular(t).avisos.some((a) => a.nivel === 'erro' && /porta-temperos/.test(a.msg)), 'porta-temperos estreito vira erro');
});

test('larguras: nunca coluna negativa; par automático não junta coluna de 2 portas', () => {
  const s = E.specPadrao('roupeiro'); s.L = 2000;
  s.colunas = [600, 600, 900, 500].map((w) => E.novaColuna(w, [E.novaSecao('portas')]));
  const m = E.calcular(s);
  assert.ok(m.colunas.every((c) => c.larg > 100), 'todas as colunas positivas: ' + m.colunas.map((c) => Math.round(c.larg)));
  assert.ok(Math.abs(m.colunas.reduce((t, c) => t + c.larg, 0) - 2000) < 1, 'fecha a largura total');
  s.colunas = [460, 460, 700, 380].map((w) => E.novaColuna(w, [E.novaSecao('portas')]));
  const m2 = E.calcular(s);
  assert.ok(!m2.avisos.some((a) => a.nivel === 'erro'), 'sem porta sem dobradiça');
});

test('ripado: sobre chapa, vazado (quadro sem chapa) e muxarabi (grade cruzada)', () => {
  const s = E.specPadrao('aereo'); s.frentes.estilo = 'ripada';
  Object.assign(s.frentes.ripa, { modelo: 'vazado', largura: 40, espaco: 20 });
  let m = E.calcular(s);
  assert.ok(!m.pecas.some((p) => p.nome === 'Porta'), 'vazado: porta sem chapa');
  assert.ok(m.pecas.some((p) => / · montante$/.test(p.nome)) && m.pecas.some((p) => p.nome === 'Ripa'), 'vazado: quadro + ripas');
  s.frentes.ripa.modelo = 'muxarabi';
  m = E.calcular(s);
  const rip = m.pecas.filter((p) => p.nome === 'Ripa');
  assert.ok(rip.some((p) => p.dz > p.dx) && rip.some((p) => p.dx > p.dz), 'muxarabi: ripas verticais e horizontais');
  assert.ok(m.ferragens.some((f) => /muxarabi/.test(f.item)), 'lista cita o muxarabi');
});

test('muxarabi: sobreposto em duas camadas e chapa furada (quadrado ou redondo)', () => {
  const s = E.specPadrao('aereo'); s.frentes.estilo = 'ripada';
  Object.assign(s.frentes.ripa, { modelo: 'muxarabi', muxarabi: 'sobreposto', largura: 30, espaco: 20 });
  let m = E.calcular(s);
  const ys = new Set(m.pecas.filter((p) => p.nome === 'Ripa').map((p) => p.y));
  assert.ok(ys.size >= 2, 'sobreposto: duas camadas');
  s.frentes.ripa.muxarabi = 'furado'; s.frentes.ripa.furo = 'redondo';
  m = E.calcular(s);
  const portas = m.pecas.filter((p) => p.nome === 'Porta');
  assert.ok(portas.length && portas.every((p) => p.furos && p.furos.formato === 'redondo' && p.furos.nx * p.furos.nz > 10), 'portas furadas');
  portas.forEach((p) => { const f = p.furos; assert.ok(f.x0 >= 69 && f.x0 + (f.nx - 1) * f.passo + f.tam <= p.dx - 69, 'margem da dobradiça'); });
  assert.ok(m.ferragens.some((f) => /chapa furada/.test(f.item)), 'lista com os furos');
});

test('muxarabi sobreposto: horizontais na frente, medidas próprias e camada saliente', () => {
  const s = E.specPadrao('aereo'); s.frentes.estilo = 'ripada';
  Object.assign(s.frentes.ripa, { modelo: 'muxarabi', muxarabi: 'sobreposto', frenteMux: 'horizontal', espessura: 15, largura: 20, espaco: 30, difH: true, larguraH: 45, espacoH: 25 });
  const m = E.calcular(s);
  const rip = m.pecas.filter((p) => p.nome === 'Ripa');
  const hz = rip.filter((p) => p.dx > p.dz), vt = rip.filter((p) => p.dz > p.dx);
  assert.ok(hz.every((p) => p.dz === 45) && vt.every((p) => p.dx === 20), 'medidas próprias');
  assert.ok(Math.max(...hz.map((p) => -p.y)) > Math.max(...vt.map((p) => -p.y)), 'horizontais na frente');
  assert.ok(m.avisos.some((a) => /saliente/.test(a.msg)), 'avisa a camada saliente');
});

test('puxador usinado (recorte) dentro da frente e painel canelado numa peça só por frente', () => {
  for (const r of ['canto', 'oval', 'quadrado', 'rasgo']) {
    const s = E.specPadrao('roupeiro'); s.puxador.tipo = 'recorte'; s.puxador.recorte = r;
    const m = E.calcular(s);
    const fr = m.pecas.filter((p) => p.recortes);
    assert.ok(fr.length >= 2, r + ': frentes com recorte');
    fr.forEach((p) => p.recortes.forEach((rc) => rc.pts.forEach((q) => assert.ok(q[0] >= -0.1 && q[0] <= p.dx + 0.1 && q[1] >= -0.1 && q[1] <= p.dz + 0.1, r + ': recorte dentro da frente'))));
  }
  const c = E.specPadrao('balcao'); c.frentes.estilo = 'ripada'; Object.assign(c.frentes.ripa, { modelo: 'canelado', canelado: 'milano' });
  const mc = E.calcular(c);
  const nFr = mc.pecas.filter((p) => /^Porta$|^Frente gaveta$/.test(p.nome)).length;
  assert.strictEqual(mc.pecas.filter((p) => p.nome === 'Usinagem canelada').length, nFr, 'uma usinagem por frente');
  assert.ok(!mc.pecas.some((p) => p.nome === 'Usinagem canelada' && p.cortavel), 'usinagem fora do plano de corte');
});

test('tulha tomba para fora, respiro do forno, calceiro e altura de gaveta pelo uso', () => {
  const g = E.specPadrao('gabinete'); g.colunas[1].secoes = [E.novaSecao('tulha')];
  const mg = E.calcular(g);
  const cj = mg.conjuntos.find((c) => c.nome === 'Tulha');
  assert.ok(cj && cj.tipo === 'giro' && cj.eixo === 'x' && cj.angulo > 0, 'tulha gira na base, para fora');
  assert.ok(mg.pecas.some((p) => p.nome === 'Cesto da tulha (aramado)' && p.conj === cj.id), 'cesto gira junto');
  const t = E.calcular(E.specPadrao('torre'));
  assert.ok(t.pecas.some((p) => p.nome === 'Grade de ventilação do forno'), 'grade no rodapé');
  assert.ok(t.pecas.some((p) => /respiro do forno/.test(p.obs || '') && /^Prateleira fixa|^Base|^Travessa/.test(p.nome)), 'vão do respiro');
  const r = E.specPadrao('roupeiro'); r.colunas[0].secoes[0].interno = [{ tipo: 'calceiro' }, { tipo: 'cabideiro', uso: 'medio' }];
  const mr = E.calcular(r);
  assert.ok(mr.pecas.some((p) => p.nome === 'Calceiro deslizante (aramado)' && p.conj), 'calceiro deslizante');
  const gv = E.specPadrao('gaveteiro'); gv.colunas[0].secoes[0].itens[0].uso = 'moletons'; gv.colunas[0].secoes[0].itens[0].altura = E.USOS_GAVETA.moletons.util + 40;
  const mv = E.calcular(gv);
  const f = mv.pecas.find((p) => p.nome === 'Frente gaveta' && /moletons/.test(p.obs));
  assert.ok(f && f.dz === 290, 'gaveta de moletons com 29 cm de frente');
});

test('gaveta larga com fundo de 9 mm; criado-mudo com nicho em cima', () => {
  const g = E.specPadrao('gaveteiro'); g.L = 900; g.colunas = [E.novaColuna(900, [E.novaSecao('gavetas', { itens: E.itensGaveta(3) })])];
  const m = E.calcular(g);
  assert.ok(m.pecas.filter((p) => p.nome === 'Fundo gaveta').every((p) => p.dz === 9), 'fundo 9 mm em gaveta de 90 cm');
  const c = E.specPadrao('criado');
  assert.deepStrictEqual(c.colunas[0].secoes.map((s) => s.tipo), ['gavetas', 'nicho']);
});

test('marmoraria: recortes na pedra, legenda e conflito com a marcenaria', () => {
  const s = E.specPadrao('balcao'); s.pedra.ativa = true; s.cuba.ativa = true; s.cuba.centro = 900; s.cuba.modelo = 'inox50'; s.colunas = E.autoColunas(s);
  s.pedra.cooktop = { ativo: true, modelo: 'c4' }; s.pedra.acessorios = [{ tipo: 'tomada', x: 2200 }]; s.pedra.borda = 'meia'; s.pedra.saia = 40; s.pedra.avancoFrente = 30;
  const m = E.calcular(E.normalizar(s));
  const p = m.pecas.find((x) => x.nome === 'Pedra / bancada');
  assert.ok(p.recortesTampo.length >= 4 && p.legenda.length >= 4, 'cuba, torneira, cooktop e tomada');
  assert.ok(m.pecas.some((x) => x.nome === 'Saia da bancada') && m.pecas.some((x) => x.nome === 'Rodabancada'));
  const g = E.specPadrao('balcao'); g.pedra.ativa = true; g.cuba.ativa = true; g.cuba.centro = 900; g.cuba.modelo = 'gourmet70'; g.colunas = E.autoColunas(g);
  assert.ok(E.calcular(E.normalizar(g)).avisos.some((a) => a.nivel === 'erro' && /Marmoraria/.test(a.msg)), 'cuba grande bate na marcenaria');
});

test('caderno do ambiente: posições, planta-chave e elevação de todos os móveis', () => {
  const C = require('../src/marce/ui/caderno.js');
  const ms = [['balcao', 'M01'], ['aereo', 'M02'], ['torre', 'M03']].map(([t, c]) => { const s = E.specPadrao(t); s.codigo = c; return { id: c, spec: s }; });
  const lista = C.montarModelos({ moveis: ms });
  assert.strictEqual(lista.length, 3);
  assert.ok(lista.every((it) => it.pos && isFinite(it.pos.x) && it.M.pecas.length));
  assert.ok(lista.find((it) => it.spec.tipo === 'aereo').pos.z >= 1400, 'aéreo no alto');
  assert.ok(lista.find((it) => it.spec.tipo === 'torre').pos.x >= 2400, 'torre depois do balcão');
  const pl = C.plantaChave(lista, 200, 120, '#a88a80'), el = C.elevacao(lista, 300, 150, '#a88a80', '#c0392b');
  ['M01', 'M02', 'M03'].forEach((c) => { assert.ok(pl.includes('>' + c + '<'), 'planta com ' + c); assert.ok(el.includes('>' + c + '<'), 'elevação com ' + c); });
});

test('marmoraria com blocos do fabricante: cuba, torneira e cooktop da biblioteca', () => {
  const s = E.specPadrao('balcao'); s.pedra.ativa = true; s.cuba.ativa = true; s.cuba.centro = 900; s.colunas = E.autoColunas(s);
  s.cuba.bib = { id: 'b1', nome: 'Cuba Slim L.33050', marca: 'Deca', medidas: [500, 400, 180] };
  s.pedra.torneiraBib = { id: 'b2', nome: 'Torneira 1195.C', marca: 'Deca', medidas: [320, 60, 200] };
  s.pedra.cooktop = { ativo: true, modelo: 'c4', centro: 2000, bib: { id: 'b3', nome: 'Cooktop Indução 94734', marca: 'Tramontina', medidas: [590, 520, 60] } };
  const m = E.calcular(E.normalizar(s));
  const pec = (n) => m.pecas.find((p) => p.biblio && p.biblio.id === n);
  assert.ok(pec('b1') && pec('b2') && pec('b3'), 'os três blocos entram no móvel');
  const p = m.pecas.find((x) => x.nome === 'Pedra / bancada');
  const cuba = p.recortesTampo.find((r) => r.tipo === 'cuba');
  const xs = cuba.pts.map((q) => q[0]);
  assert.ok(Math.abs(Math.max(...xs) - Math.min(...xs) - 470) < 1, 'recorte da cuba desconta a aba de 15 mm');
  assert.ok(p.legenda.some((t) => /Deca/.test(t)), 'legenda com a marca');
});

// regressões da varredura (fuzz de ~80 mil combinações)
test('varredura: pés dentro do móvel, dobradiças em porta baixa, recortes dentro da pedra', () => {
  let s = E.specPadrao('balcao'); s.base.tipo = 'pes'; s.colunas = E.autoColunas(s);
  let m = E.calcular(s);
  m.pecas.filter((p) => p.nome === 'Pé regulável').forEach((p) => assert.ok(p.x >= 0 && p.x + p.dx <= s.L + 0.01, 'pé dentro do móvel'));
  s = E.specPadrao('torre'); s.H = 1850; s.colunas = E.autoColunas(s); m = E.calcular(s);
  const canecos = m.pecas.filter((p) => /caneco/.test(p.nome));
  for (let i = 0; i < canecos.length; i++) for (let k = i + 1; k < canecos.length; k++) {
    const a = canecos[i], b = canecos[k];
    const sob = a.x < b.x + b.dx && b.x < a.x + a.dx && a.z < b.z + b.dz && b.z < a.z + a.dz && a.y < b.y + b.dy && b.y < a.y + a.dy;
    assert.ok(!sob, 'canecos não se sobrepõem');
  }
  s = E.specPadrao('balcao'); s.D = 350; s.pedra.ativa = true; s.pedra.cooktop = { ativo: true, modelo: 'c4', centro: 1800 }; s.colunas = E.autoColunas(s);
  m = E.calcular(s);
  assert.ok(m.avisos.some((e) => e.nivel === 'erro' && /cooktop sai da pedra/.test(e.msg)), 'cooktop fora da pedra vira erro');
});

test('varredura: escrivaninha respeita a coluna do gaveteiro, aviso sem "undefined", personalizado com pedra', () => {
  let s = E.specPadrao('escrivaninha'); s.L = 2000; s.colunas = E.autoColunas(s);
  assert.strictEqual(s.colunas[0].largura, 450, 'gaveteiro com 45 cm, o resto para as pernas');
  s = E.specPadrao('balcao'); s.colunas = E.autoColunas(s); s.colunas[3].secoes[0].cooktop = true; s.colunas[3].largura = 500;
  const m = E.calcular(s);
  assert.ok(!m.avisos.some((a) => /undefined/.test(a.msg)), 'sem "undefined" nos avisos');
  s = E.specPadrao('personalizado'); s.pedra.ativa = true; s.colunas = E.autoColunas(s);
  assert.ok(E.calcular(s).pecas.some((p) => p.nome === 'Pedra / bancada'), 'personalizado ganha a pedra');
  s = E.specPadrao('roupeiro'); s.colunas = E.autoColunas(s);
  const chapas = E.orcamento(E.calcular(s)).linhas.filter((l) => l.grupo === 'chapas' && /^Chapa/.test(l.item));
  assert.ok(chapas.length >= 3 && chapas.some((l) => /Carvalho/.test(l.item)), 'orçamento separa as chapas por material');
});

// ------------------------------------------------------------------ ferragens por tabela (1.45.0): dobradiças
const REGRAS_ARQ = require('../src/marce/ferragens_regras.json');

test('ferragens_regras.json é igual às regras de fábrica do motor', () => {
  const arq = JSON.parse(JSON.stringify(REGRAS_ARQ)); delete arq.leia;
  assert.deepStrictEqual(arq, E.REGRAS_PADRAO);
  assert.deepStrictEqual(E.definirRegras(REGRAS_ARQ).dobradicas, E.REGRAS_PADRAO.dobradicas);
});

test('dobradiças pela tabela: até 90 cm = 2, até 160 = 3, até 200 = 4, acima = 5', () => {
  E.definirRegras(null);
  [[1000, 900, 2], [1700, 1600, 3], [1900, 1800, 4], [2100, 2000, 4], [2200, 2100, 5], [2600, 2500, 5]].forEach(([H, alt, n]) => {
    const s = E.specPadrao('roupeiro'); s.H = H; s.colunas = E.autoColunas(s);
    const p = E.calcular(s).pecas.find((x) => x.meta && x.meta.tipo === 'porta');
    assert.strictEqual(p.dz, alt);
    assert.strictEqual(p.meta.nDobradicas, n, 'porta de ' + alt + ' mm: ' + n + ' dobradiças');
  });
});

test('3 móveis padrão (gaveteiro, armário de porta, aéreo): dobradiças a 10 cm das pontas e tipo pela montagem', () => {
  E.definirRegras(null);
  const casos = { gaveteiro: E.specPadrao('gaveteiro'), armario: E.specPadrao('balcao'), aereo: E.specPadrao('aereo') };
  Object.values(casos).forEach((s) => { s.colunas = E.autoColunas(s); });
  Object.keys(casos).forEach((k) => {
    const M = E.calcular(casos[k]);
    const r = E.conferirDobradicas(M)[0];
    assert.ok(r.ok, k + ': ' + r.detalhe);
  });
  // aéreo de 70 cm: 2 dobradiças, a 10 cm de cada ponta; reta na lateral de fora, curva na divisória
  const A = E.calcular(casos.aereo);
  const portas = A.pecas.filter((p) => p.meta && p.meta.tipo === 'porta').sort((a, b) => a.x - b.x);
  portas.forEach((pt) => {
    const cs = A.pecas.filter((c) => /\(caneco\)$/.test(c.nome) && c.conj === pt.conj).map((c) => c.z + c.dz / 2).sort((a, b) => a - b);
    assert.strictEqual(cs.length, 2);
    assert.ok(Math.abs(cs[0] - pt.z - 100) < 0.6 && Math.abs(pt.z + pt.dz - cs[1] - 100) < 0.6, 'a 10 cm das pontas');
  });
  assert.strictEqual(portas[0].meta.hinge, 'reta');
  assert.strictEqual(portas[1].meta.hinge, 'curva');
  const emb = E.specPadrao('aereo'); emb.frentes.montagem = 'embutida'; emb.colunas = E.autoColunas(emb);
  assert.ok(E.calcular(emb).pecas.filter((p) => p.meta && p.meta.tipo === 'porta').every((p) => p.meta.hinge === 'superCurva'), 'embutida: super curva');
  // gaveteiro: nenhuma dobradiça
  assert.strictEqual(E.calcular(casos.gaveteiro).pecas.filter((p) => /Dobradiça/.test(p.nome)).length, 0);
});

test('regras editadas pela Laís mudam o móvel; número errado no arquivo volta para o padrão', () => {
  try {
    const r = JSON.parse(JSON.stringify(REGRAS_ARQ));
    r.dobradicas.quantidadePorAltura = [{ ate: 900, quantidade: 3 }, { ate: null, quantidade: 6 }];
    r.dobradicas.distanciaDasPontas = 80;
    r.dobradicas.pesoPorDobradicaKg = 'muito'; // inválido: fica 4
    r.dobradicas.tipoPorMontagem.meiaSobreposta = 'torta'; // inválido: fica curva
    const ok = E.definirRegras(r);
    assert.strictEqual(ok.dobradicas.pesoPorDobradicaKg, 4);
    assert.strictEqual(ok.dobradicas.tipoPorMontagem.meiaSobreposta, 'curva');
    const s = E.specPadrao('aereo'); s.colunas = E.autoColunas(s);
    const M = E.calcular(s);
    const pt = M.pecas.find((p) => p.meta && p.meta.tipo === 'porta');
    assert.strictEqual(pt.meta.nDobradicas, 3);
    const cs = M.pecas.filter((c) => /\(caneco\)$/.test(c.nome) && c.conj === pt.conj).map((c) => c.z + c.dz / 2).sort((a, b) => a - b);
    assert.ok(Math.abs(cs[0] - pt.z - 80) < 0.6, 'a 8 cm da ponta');
    assert.ok(E.conferirDobradicas(M)[0].ok);
    // máximo por porta baixo demais: conferência avisa
    E.definirRegras({ dobradicas: { maximoPorPorta: 3 } });
    const R = E.calcular(E.specPadrao('roupeiro'));
    assert.ok(R.avisos.some((a) => /máximo das suas regras/.test(a.msg)), 'avisa porta alta com poucas dobradiças');
    assert.strictEqual(R.avisos.filter((a) => /máximo das suas regras/.test(a.msg)).length, R.avisos.filter((a) => /máximo das suas regras/.test(a.msg)).map((a) => a.msg.split(':')[0]).filter((v, i, l) => l.indexOf(v) === i).length, 'um aviso por faixa');
  } finally {
    E.definirRegras(null);
  }
});

test('conferência das dobradiças passa em todos os cenários', () => {
  E.definirRegras(null);
  cenarios().forEach(([nome, s]) => {
    const r = E.conferirDobradicas(E.calcular(s))[0];
    assert.ok(r.ok, nome + ': ' + r.detalhe);
  });
});

// ------------------------------------------------------------------ ferragens por tabela (1.46.0): corrediças
test('corrediça pela tabela: a maior que cabe, com 10 mm de folga no fundo', () => {
  E.definirRegras(null);
  // gaveteiro de 50 cm: profundidade útil 494 → 450 (500 + 10 não cabe); 56 cm: 554 → 500; 57 cm: 564 → 550
  [[500, 450], [560, 500], [570, 550], [620, 550], [420, 400], [365, 300], [370, 350], [300, 250]].forEach(([D, len]) => {
    const s = E.specPadrao('gaveteiro'); s.D = D; s.colunas = E.autoColunas(s);
    const M = E.calcular(s);
    const tr = M.pecas.filter((p) => p.nome === 'Corrediça telescópica (perfil fixo)');
    assert.ok(tr.length > 0, 'D ' + D + ': tem corrediça');
    tr.forEach((p) => assert.strictEqual(p.dy, len, 'D ' + D + ': corrediça de ' + len));
    assert.ok(E.conferirCorredicas(M)[0].ok, E.conferirCorredicas(M)[0].detalhe);
    assert.ok(M.ferragens.some((f) => f.item === 'Corrediça telescópica ' + len + ' mm (par)'), 'lista de compras com ' + len);
  });
  // rasa demais: erro técnico explica a menor da tabela
  const r = E.specPadrao('gaveteiro'); r.D = 250; r.colunas = E.autoColunas(r);
  assert.ok(E.calcular(r).avisos.some((a) => a.nivel === 'erro' && /não comporta corrediça \(a menor da tabela tem 250 mm/.test(a.msg)));
});

test('3 móveis padrão: corrediças conferidas (gaveteiro, armário de porta com gaveta interna, aéreo sem gavetas)', () => {
  E.definirRegras(null);
  const g = E.specPadrao('gaveteiro'); g.colunas = E.autoColunas(g);
  const a = E.specPadrao('roupeiro'); a.colunas = E.autoColunas(a); a.colunas[0].secoes[0].interno = [{ tipo: 'gavetas', qtd: 2 }, { tipo: 'prateleiras' }];
  const ae = E.specPadrao('aereo'); ae.colunas = E.autoColunas(ae);
  [g, a, ae].forEach((s) => { const r = E.conferirCorredicas(E.calcular(s))[0]; assert.ok(r.ok, r.detalhe); });
  const oc = E.specPadrao('gaveteiro'); oc.gavetas.corredica = 'oculta'; oc.colunas = E.autoColunas(oc);
  const M = E.calcular(oc);
  assert.ok(M.pecas.some((p) => p.nome === 'Corrediça oculta (trilho fixo)'));
  assert.ok(E.conferirCorredicas(M)[0].ok);
});

test('corrediças editadas pela Laís: só os tamanhos que ela compra e folga maior no fundo', () => {
  try {
    E.definirRegras({ corredicas: { comprimentos: [300, 400, '500', 400, 'x'], folgaFundo: 20 } });
    assert.deepStrictEqual(E.regrasFerragens().corredicas, { comprimentos: [300, 400, 500], folgaFundo: 20 });
    const s = E.specPadrao('gaveteiro'); s.D = 560; s.colunas = E.autoColunas(s);
    const M = E.calcular(s);
    M.pecas.filter((p) => p.nome === 'Corrediça telescópica (perfil fixo)').forEach((p) => assert.strictEqual(p.dy, 500));
    assert.ok(E.conferirCorredicas(M)[0].ok);
    E.definirRegras({ corredicas: { comprimentos: [], folgaFundo: 999 } });
    assert.deepStrictEqual(E.regrasFerragens().corredicas, E.REGRAS_PADRAO.corredicas, 'lista vazia ou folga absurda: volta o padrão');
  } finally {
    E.definirRegras(null);
  }
});

test('conferência das corrediças passa em todos os cenários', () => {
  E.definirRegras(null);
  cenarios().forEach(([nome, s]) => {
    const r = E.conferirCorredicas(E.calcular(s))[0];
    assert.ok(r.ok, nome + ': ' + r.detalhe);
  });
});

// ------------------------------------------------------------------ ferragens por tabela (1.47.0): puxadores
test('puxador pelo tipo de móvel: cava nas bases, passante nos aéreos, perfil nas torres e no lavabo, toque no rack', () => {
  E.definirRegras(null);
  const esperado = { balcao: 'cava', gaveteiro: 'cava', aereo: 'passante', torre: 'perfil', geladeira: 'perfil', gabinete: 'perfil', rack: 'toque', roupeiro: 'cava', estante: 'cava' };
  Object.keys(esperado).forEach((t) => {
    const s = E.specPadrao(t);
    assert.strictEqual(s.puxador.tipo, esperado[t], t);
    s.colunas = E.autoColunas(s);
    const M = E.calcular(s);
    assert.ok(M.ok, t + ' gera sem erro');
    assert.ok(E.conferirPuxadores(M)[0].ok, t + ': ' + E.conferirPuxadores(M)[0].detalhe);
  });
  // trocar o tipo: o padrão acompanha; o que ela escolheu fica
  let s = E.specPadrao('balcao');
  assert.strictEqual(E.aplicarTipo(s, 'aereo').puxador.tipo, 'passante');
  s.puxador.tipo = 'barra';
  assert.strictEqual(E.aplicarTipo(s, 'aereo').puxador.tipo, 'barra');
  // móvel salvo com outro puxador não muda ao abrir de novo
  const salvo = E.specPadrao('aereo'); salvo.puxador.tipo = 'cava';
  assert.strictEqual(E.normalizar(JSON.parse(JSON.stringify(salvo))).puxador.tipo, 'cava');
});

test('puxadores editados pela Laís; tipo que não existe volta para o padrão', () => {
  try {
    E.definirRegras({ puxadores: { porTipoDeMovel: { aereo: 'perfil', rack: 'xpto', gabinete: 'meu' }, outros: 'alca' } });
    assert.strictEqual(E.specPadrao('aereo').puxador.tipo, 'perfil');
    assert.strictEqual(E.specPadrao('rack').puxador.tipo, 'alca', 'tipo inválido: usa o de outros');
    assert.strictEqual(E.specPadrao('gabinete').puxador.tipo, 'alca', '"da minha biblioteca" não vale como padrão');
    assert.strictEqual(E.specPadrao('roupeiro').puxador.tipo, 'alca');
    assert.strictEqual(E.specPadrao('balcao').puxador.tipo, 'cava', 'o que ela não mexeu continua de fábrica');
  } finally {
    E.definirRegras(null);
  }
});

test('conferência: puxadores de frentes vizinhas que se encostam', () => {
  const pux = (conj, col, x, z) => ({ nome: 'Puxador alça', grupo: 'ferragem', conj, col, x, y: -28, z, dx: 160, dy: 28, dz: 12 });
  assert.deepStrictEqual(E.conflitosPuxadores([pux('C1', 0, 100, 500), pux('C2', 1, 270, 500)]), [{ colA: 1, colB: 2, vao: 10 }]);
  assert.strictEqual(E.conflitosPuxadores([pux('C1', 0, 100, 500), pux('C2', 1, 300, 500)]).length, 0, '4 cm: ok');
  assert.strictEqual(E.conflitosPuxadores([pux('C1', 0, 100, 500), pux('C1', 0, 200, 500)]).length, 0, 'mesma frente: ok');
  assert.strictEqual(E.conflitosPuxadores([{ nome: 'Perfil testeira 45°', grupo: 'ferragem', conj: 'C1', col: 0, x: 0, y: -18, z: 0, dx: 600, dy: 18, dz: 18 }, { nome: 'Perfil testeira 45°', grupo: 'ferragem', conj: 'C2', col: 1, x: 603, y: -18, z: 0, dx: 600, dy: 18, dz: 18 }]).length, 0, 'perfil contínuo é de propósito');
  cenarios().forEach(([nome, s]) => { const r = E.conferirPuxadores(E.calcular(s))[0]; assert.ok(r.ok, nome + ': ' + r.detalhe); });
});

test('frente ripada com canto arredondado: as ripas seguem a curva em qualquer raio', () => {
  for (const raio of [20, 35, 50, 80, 150]) for (const direcao of ['vertical', 'horizontal']) {
    const s = E.specPadrao('balcao'); s.cantos = { ativo: true, raio };
    s.frentes.estilo = 'ripada'; s.frentes.ripa = Object.assign({}, s.frentes.ripa, { modelo: 'sobre', direcao, largura: 20, espaco: 10, espessura: 9 });
    const m = E.calcular(s);
    const canto = m.pecas.filter((p) => /^Canto arredondado/.test(p.nome));
    const rs = m.pecas.filter((p) => /^Ripa (da curva|curvada)/.test(p.nome));
    assert.ok(rs.length >= 2, `R${raio} ${direcao}: ripas na curva (${rs.length})`);
    const r = canto[0].dx, Tf = -canto[0].y;
    for (const p of rs) {
      assert.strictEqual(p.forma.plano, 'xy');
      const pts = p.forma.pts.map((q) => [p.x + q[0], p.y + q[1]]);
      const dir = pts[0][0] > s.L / 2;
      const cx = dir ? s.L - r : r, cy = r - Tf;
      pts.forEach(([x, y]) => {
        const d = Math.hypot(x - cx, y - cy);
        assert.ok(d >= r - 0.6, `R${raio} ${direcao}: ripa não entra na curva (${d.toFixed(1)} < ${r})`);
        assert.ok(d <= r + 9 + 10.6 + 0.6, `R${raio} ${direcao}: ripa encostada na curva`);
        assert.ok(dir ? x >= cx - 0.6 : x <= cx + 0.6, 'fica no quarto de círculo do canto');
        assert.ok(y <= cy + 0.6, 'fica no quarto de círculo do canto');
      });
    }
    if (direcao === 'vertical') {
      // ripas em leque sem se encostar: ângulos crescentes com passo ≥ largura
      const esq = rs.filter((p) => p.x < s.L / 2).map((p) => { const c = p.forma.pts.reduce((a, q) => [a[0] + (p.x + q[0]) / 4, a[1] + (p.y + q[1]) / 4], [0, 0]); return Math.atan2(c[1] - (r - Tf), c[0] - r); }).sort((a, b) => a - b);
      for (let i = 1; i < esq.length; i++) assert.ok((esq[i] - esq[i - 1]) * (r + 4.5) >= 29, `R${raio}: passo das ripas na curva`);
    }
  }
});
