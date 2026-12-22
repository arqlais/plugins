/*
 * planê.mob — motor de marcenaria paramétrica
 * ------------------------------------------------------------------
 * JavaScript puro (sem DOM, sem SketchUp). Recebe a especificação do
 * móvel (spec) e devolve o modelo completo: vãos, peças 3D, conjuntos
 * móveis (portas/gavetas que abrem), conferência técnica, ferragens,
 * detalhamento de elementos e resumo.
 *
 * Unidades: milímetros. Coordenadas do móvel, visto de frente:
 *   x -> direita  (0 = face externa da lateral esquerda)
 *   y -> fundo    (0 = face frontal da caixaria; frentes sobrepostas em y<0)
 *   z -> cima     (0 = base do volume / piso)
 */
(function (root, factory) {
  var api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  else root.MarceEngine = api;
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  // ------------------------------------------------------------------
  // Utilidades
  // ------------------------------------------------------------------
  function clone(o) { return JSON.parse(JSON.stringify(o)); }
  function r1(v) { return Math.round(v * 10) / 10; }
  function isNum(v) { return typeof v === 'number' && isFinite(v); }
  function num(v, d) { var n = parseFloat(v); return isFinite(n) ? n : d; }
  function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }
  function deepMerge(base, over) {
    if (over === undefined || over === null) return base;
    if (Array.isArray(base) || Array.isArray(over) || typeof base !== 'object' || typeof over !== 'object' || base === null) return over;
    var out = {};
    Object.keys(base).forEach(function (k) { out[k] = base[k]; });
    Object.keys(over).forEach(function (k) { out[k] = (k in base) ? deepMerge(base[k], over[k]) : over[k]; });
    return out;
  }
  function fmtNum(v, dec) { return Number(v).toFixed(dec).replace('.', ','); }
  function fmtM(mm) { return fmtNum(mm / 1000, 3) + ' m'; }
  function fmtCm(mm) {
    var cm = mm / 10;
    return (Math.abs(cm - Math.round(cm)) < 0.05 ? String(Math.round(cm)) : fmtNum(cm, 1)) + ' cm';
  }
  function fmtMm(mm) { return (Math.abs(mm - Math.round(mm)) < 0.05 ? String(Math.round(mm)) : fmtNum(mm, 1)) + ' mm'; }

  var CORREDICAS = [250, 300, 350, 400, 450, 500, 550]; // comprimentos de fábrica (os que valem: REGRAS.corredicas)

  // ------------------------------------------------------------------
  // Catálogos de opções
  // ------------------------------------------------------------------
  var TIPOS = {
    balcao: { label: 'Balcão', nome: 'Armário balcão', L: 2400, D: 580, H: 880, base: 'rodape', baseAltura: 100, topo: 'travessas', folgaTopo: 3, prateleiras: 1, larguraMax: 600 },
    aereo: { label: 'Aéreo', nome: 'Armário aéreo', L: 2400, D: 350, H: 700, base: 'suspenso', baseAltura: 0, topo: 'chapa', folgaTopo: 0, prateleiras: 1, larguraMax: 600, elevacao: 1500 },
    torre: { label: 'Torre', nome: 'Torre quente', L: 640, D: 580, H: 2200, base: 'rodape', baseAltura: 100, topo: 'chapa', folgaTopo: 0, prateleiras: 1, larguraMax: 640 },
    gaveteiro: { label: 'Gaveteiro', nome: 'Gaveteiro', L: 900, D: 500, H: 800, base: 'rodape', baseAltura: 100, topo: 'chapa', folgaTopo: 0, prateleiras: 0, larguraMax: 600 },
    roupeiro: { label: 'Guarda-roupa', nome: 'Guarda-roupa', L: 2700, D: 600, H: 2500, base: 'rodape', baseAltura: 100, topo: 'chapa', folgaTopo: 0, prateleiras: 2, larguraMax: 500 },
    estante: { label: 'Estante', nome: 'Estante', L: 1800, D: 350, H: 2000, base: 'rodape', baseAltura: 80, topo: 'chapa', folgaTopo: 0, prateleiras: 3, larguraMax: 600 },
    gabinete: { label: 'Gabinete banheiro', nome: 'Gabinete', L: 800, D: 480, H: 550, base: 'suspenso', baseAltura: 0, topo: 'travessas', folgaTopo: 3, prateleiras: 0, larguraMax: 600, elevacao: 300 },
    rack: { label: 'Rack', nome: 'Rack', L: 1800, D: 450, H: 550, base: 'suspenso', baseAltura: 0, topo: 'chapa', folgaTopo: 0, prateleiras: 0, larguraMax: 600, elevacao: 250 },
    escrivaninha: { label: 'Escrivaninha', nome: 'Escrivaninha', L: 1400, D: 600, H: 750, base: 'nenhum', baseAltura: 0, topo: 'chapa', folgaTopo: 0, prateleiras: 0, larguraMax: 900 },
    criado: { label: 'Criado-mudo', nome: 'Criado-mudo', L: 500, D: 400, H: 450, base: 'suspenso', baseAltura: 0, topo: 'chapa', folgaTopo: 0, prateleiras: 0, larguraMax: 600, elevacao: 200 },
    geladeira: { label: 'Torre de geladeira', nome: 'Torre de geladeira', L: 800, D: 600, H: 2300, base: 'rodape', baseAltura: 100, topo: 'chapa', folgaTopo: 0, prateleiras: 0, larguraMax: 900 },
    personalizado: { label: 'Personalizado', nome: 'Móvel personalizado', L: 3000, D: 500, H: 2500, base: 'rodape', baseAltura: 100, topo: 'chapa', folgaTopo: 0, prateleiras: 2, larguraMax: 900 }
  };

  // Cômodo: decide quais móveis aparecem primeiro e a umidade (materiais) do ambiente
  var COMODOS = {
    cozinha: { label: 'Cozinha', ambiente: 'cozinha', tipos: ['balcao', 'aereo', 'torre', 'geladeira', 'gaveteiro', 'personalizado'] },
    sala: { label: 'Sala', ambiente: 'seco', tipos: ['rack', 'estante', 'aereo', 'personalizado'] },
    quarto: { label: 'Quarto', ambiente: 'seco', tipos: ['roupeiro', 'criado', 'gaveteiro', 'escrivaninha', 'estante', 'personalizado'] },
    escritorio: { label: 'Escritório', ambiente: 'seco', tipos: ['escrivaninha', 'estante', 'aereo', 'gaveteiro', 'personalizado'] },
    banheiro: { label: 'Banheiro', ambiente: 'banheiro', tipos: ['gabinete', 'aereo', 'personalizado'] },
    lavanderia: { label: 'Lavanderia', ambiente: 'lavanderia', tipos: ['balcao', 'aereo', 'personalizado'] },
    closet: { label: 'Closet', ambiente: 'seco', tipos: ['roupeiro', 'gaveteiro', 'estante', 'personalizado'] }
  };
  function comodoDoTipo(tipo, ambiente) {
    if (ambiente === 'banheiro') return 'banheiro';
    if (ambiente === 'lavanderia') return 'lavanderia';
    if (ambiente === 'cozinha' || ['balcao', 'torre', 'geladeira'].indexOf(tipo) >= 0) return 'cozinha';
    return { rack: 'sala', estante: 'sala', escrivaninha: 'escritorio', criado: 'quarto', roupeiro: 'quarto', gabinete: 'banheiro', gaveteiro: 'quarto' }[tipo] || 'sala';
  }

  var AMBIENTES = {
    seco: { label: 'Seco', texto: 'Caixaria em MDP/MDF BP; portas em MDF (aceita laca e lâmina natural).',
      caixa: 'MDP ou MDF BP 18 mm', frentes: 'MDF BP 18 mm (aceita laca e lâmina natural)', fundo: 'HDF 6 mm', larguraMax: 600 },
    cozinha: { label: 'Cozinha', texto: 'MDP BP ou MDF RU com laminado nas frentes; sóculo 10 × 10 cm; bancada final 85–95 cm; portas até 60 cm.',
      caixa: 'MDP BP ou MDF RU (resistente à umidade) 18 mm', frentes: 'MDF BP ou MDF com laminado de alta pressão nas áreas de água e cocção', fundo: 'HDF 6 mm (módulo da pia sem fundo ou com fundo removível)', larguraMax: 600 },
    banheiro: { label: 'Banheiro', texto: 'MDF RU obrigatório, fitas seladas; gabinete suspenso ou com rodapé em pedra; portas até 50 cm.',
      caixa: 'MDF RU (resistente à umidade) 18 mm', frentes: 'MDF RU 18 mm com fita de borda selada (PVC/ABS)', fundo: 'MDF RU 6 mm ou sem fundo no módulo da cuba', larguraMax: 500 },
    lavanderia: { label: 'Lavanderia', texto: 'MDF RU na caixaria e frentes; nicho de máquina com folga ≥ 2 cm; ventilação para secadora.',
      caixa: 'MDF RU 18 mm', frentes: 'MDF RU 18 mm', fundo: 'HDF 6 mm', larguraMax: 600 }
  };

  var TIPOS_SECAO = {
    portas: 'Porta',
    gavetas: 'Gavetas',
    basculante: 'Basculante',
    temperos: 'Porta-temperos',
    lixeira: 'Lixeira',
    fruteira: 'Fruteira',
    nicho: 'Nicho',
    arco: 'Nicho em arco',
    espelho: 'Espelho em arco',
    painel: 'Painel',
    forno: 'Forno',
    micro: 'Micro-ondas',
    geladeira: 'Nicho geladeira',
    livre: 'Vão livre (até o piso)',
    correr: 'Portas de correr',
    coifa: 'Coifa / depurador',
    lavaloucas: 'Vão lava-louças',
    fogao: 'Vão fogão de encaixe',
    tulha: 'Tulha (roupa suja)',
    toalhas: 'Porta-toalhas'
  };
  // faixas que fazem sentido em cada tipo de móvel (as outras ficam em "ver todas")
  var SECOES_POR_TIPO = {
    aereo: ['portas', 'basculante', 'nicho', 'correr', 'coifa', 'micro'],
    balcao: ['portas', 'gavetas', 'temperos', 'toalhas', 'lixeira', 'fruteira', 'nicho', 'forno', 'lavaloucas', 'fogao', 'correr', 'tulha'],
    torre: ['portas', 'gavetas', 'forno', 'micro', 'nicho', 'basculante', 'temperos'],
    geladeira: ['geladeira', 'basculante', 'portas', 'nicho', 'forno', 'micro'],
    roupeiro: ['portas', 'gavetas', 'correr', 'nicho', 'basculante', 'espelho', 'tulha'],
    estante: ['nicho', 'arco', 'portas', 'gavetas', 'painel', 'espelho', 'basculante'],
    rack: ['portas', 'gavetas', 'nicho', 'basculante', 'painel'],
    gabinete: ['portas', 'gavetas', 'nicho', 'lixeira', 'tulha'],
    gaveteiro: ['gavetas', 'portas', 'nicho'],
    criado: ['gavetas', 'portas', 'nicho'],
    escrivaninha: ['gavetas', 'portas', 'nicho', 'livre']
  };
  // aparelhos de embutir no balcão: medida do aparelho (mm) e folgas recomendadas
  var ELETROS_VAO = {
    lavaloucas: { '45': { nome: 'Lava-louças 45 cm', largura: 450, altura: 820, profundidade: 570 }, '60': { nome: 'Lava-louças 60 cm', largura: 600, altura: 820, profundidade: 570 } },
    fogao: { '60': { nome: 'Fogão de encaixe 4 bocas', largura: 600, altura: 850, profundidade: 600 }, '76': { nome: 'Fogão de encaixe 5 bocas', largura: 760, altura: 850, profundidade: 620 } }
  };
  // Interior por módulos (de baixo para cima), com as alturas recomendadas
  var MODULOS_INTERNOS = {
    prateleiras: 'Prateleiras', gavetas: 'Gavetas internas', cabideiro: 'Cabideiro', calceiro: 'Calceiro', sapateira: 'Sapateira', sapDesl: 'Sapateira deslizante', pratDesl: 'Prateleira deslizante', pratVidro: 'Prateleiras de vidro', cabBasc: 'Cabideiro basculante', tabua: 'Tábua de passar retrátil', maleiro: 'Maleiro', vazio: 'Vazio'
  };
  var USOS_CABIDEIRO = {
    alto: { nome: 'alto · vestidos longos e casacos', altura: 1600 },
    medio: { nome: 'médio · camisas, blusas, paletós', altura: 1050 },
    baixo: { nome: 'baixo · calças e saias', altura: 850 },
    infantil: { nome: 'infantil · roupas de criança', altura: 800 },
    bebe: { nome: 'bebê', altura: 600 }
  };
  var REC_INTERNO = { gaveta: 170, sapateira: 190, prateleira: 330, maleiro: 400, calceiro: 700 };
  // combinações prontas (de baixo para cima)
  var INTERNOS_PRONTOS = {
    prateleiras: { nome: 'Prateleiras', mods: [{ tipo: 'prateleiras' }] },
    cabGav: { nome: 'Cabideiro + gavetas', mods: [{ tipo: 'gavetas', qtd: 2 }, { tipo: 'cabideiro', uso: 'medio' }, { tipo: 'prateleiras' }] },
    duplo: { nome: 'Cabideiro duplo', mods: [{ tipo: 'cabideiro', uso: 'baixo' }, { tipo: 'cabideiro', uso: 'medio' }] },
    vestidos: { nome: 'Vestidos longos', mods: [{ tipo: 'sapateira', qtd: 2 }, { tipo: 'cabideiro', uso: 'alto' }] },
    sapateira: { nome: 'Sapateira', mods: [{ tipo: 'sapateira' }] },
    infantil: { nome: 'Infantil', mods: [{ tipo: 'gavetas', qtd: 2 }, { tipo: 'cabideiro', uso: 'infantil' }, { tipo: 'prateleiras' }] }
  };
  // alturas ideais por uso (altura útil da caixa; a frente fica ~4 cm maior)
  var USOS_GAVETA = {
    acessorios: { nome: 'acessórios · 10 a 12 cm', util: 110 },
    intimas: { nome: 'roupas íntimas · 12 a 15 cm', util: 135 },
    camisetas: { nome: 'camisetas · 15 a 20 cm', util: 175 },
    moletons: { nome: 'moletons · 20 a 30 cm', util: 250 },
    talheres: { nome: 'talheres · 8 a 10 cm', util: 90 },
    panelas: { nome: 'panelas · 25 a 30 cm', util: 270 }
  };
  var TIPOS_ITEM_GAVETA = { gaveta: 'Gaveta', gavetao: 'Gavetão', interna: 'Gavetão c/ interna' };

  var PUXADORES = {
    cava: 'Cava 45° usinada',
    perfil: 'Perfil de alumínio',
    passante: 'Porta passante',
    alca: 'Alça',
    barra: 'Barra longa',
    botao: 'Botão',
    testeira: 'Perfil 45° (testeira)',
    recorte: 'Recorte usinado na frente',
    meu: 'Da minha biblioteca',
    toque: 'Toque (push)',
    nenhum: 'Sem puxador'
  };

  // puxador usinado na própria frente (CNC): recorte que atravessa a chapa
  var RECORTES = { canto: 'Cava de canto (¼ de círculo)', oval: 'Meia-oval na junção', quadrado: 'Recorte quadrado na junção', triangulo: 'Recorte triangular na junção', circulo: 'Cava redonda (furo Ø 70)', rasgo: 'Rasgo (fenda)' };
  // polígono do recorte no plano da frente (x da esquerda da frente, z de baixo), já na posição
  function poligonoRecorte(tipoR, w, h, info) {
    var abre = info.abre, n = 10, pts = [], k;
    function arco(cx, cz, r, a0, a1) { for (var q = 0; q <= n; q++) { var a = a0 + (a1 - a0) * q / n; pts.push([cx + Math.cos(a) * r, cz + Math.sin(a) * r]); } }
    var horizontal = abre === 'topo' || abre === 'base';
    if (tipoR === 'canto') {
      // quarto de círculo no canto de abertura (os 4 cantos juntos formam a "estrela")
      var r = Math.min(45, w / 4, h / 4);
      var cx = abre === 'esq' ? 0 : (abre === 'dir' ? w : w), cz = info.cantoBase ? 0 : h;
      if (horizontal) { cz = abre === 'base' ? 0 : h; cx = info.xc < w / 2 ? 0 : w; }
      var sx = cx === 0 ? 1 : -1, sz = cz === 0 ? 1 : -1;
      pts.push([cx, cz]);
      for (k = 0; k <= n; k++) { var a = (Math.PI / 2) * k / n; pts.push([cx + sx * r * Math.cos(a), cz + sz * r * Math.sin(a)]); }
      return pts;
    }
    if (tipoR === 'circulo') {
      var rc2 = 35, cxc = horizontal ? info.xc : (abre === 'dir' ? w - 60 : 60), czc = horizontal ? (abre === 'base' ? 60 : h - 60) : info.zc;
      for (var qc = 0; qc < 20; qc++) { var ac = 2 * Math.PI * qc / 20; pts.push([cxc + Math.cos(ac) * rc2, czc + Math.sin(ac) * rc2]); }
      return pts;
    }
    if (tipoR === 'rasgo') {
      // fenda com pontas redondas, inteira dentro da frente
      var L = Math.min(110, (horizontal ? w : h) * 0.5), e2 = 18, xc = info.xc, zc = info.zc;
      if (horizontal) { arco(xc + L / 2 - e2 / 2, zc, e2 / 2, -Math.PI / 2, Math.PI / 2); arco(xc - L / 2 + e2 / 2, zc, e2 / 2, Math.PI / 2, 3 * Math.PI / 2); }
      else { arco(xc, zc + L / 2 - e2 / 2, e2 / 2, 0, Math.PI); arco(xc, zc - L / 2 + e2 / 2, e2 / 2, Math.PI, 2 * Math.PI); }
      return pts;
    }
    if (tipoR === 'triangulo') {
      // triângulo na borda: as duas metades do par formam um losango
      var ct = Math.min(180, (horizontal ? w : h) * 0.45), pt = 45;
      var tri = [[0, -ct / 2], [pt, 0], [0, ct / 2]];
      return tri.map(function (q) {
        var u = q[0], v = q[1];
        if (abre === 'esq') return [u, info.zc + v];
        if (abre === 'dir') return [w - u, info.zc + v];
        if (abre === 'base') return [info.xc + v, u];
        return [info.xc + v, h - u];
      });
    }
    // oval e quadrado: entalhe na borda (metade do desenho em cada porta do par).
    // Desenho num quadro canônico: borda em u=0, entrando em +u, centrado em v=0.
    var prof = tipoR === 'oval' ? 24 : 36, comp = tipoR === 'oval' ? Math.min(150, (horizontal ? w : h) * 0.45) : Math.min(80, (horizontal ? w : h) * 0.4);
    var rr = tipoR === 'oval' ? prof : 10;
    pts.push([0, -comp / 2]);
    if (tipoR === 'oval') { arco(0, -comp / 2 + rr, rr, -Math.PI / 2, 0); arco(0, comp / 2 - rr, rr, 0, Math.PI / 2); }
    else { arco(prof - rr, -comp / 2 + rr, rr, -Math.PI / 2, 0); arco(prof - rr, comp / 2 - rr, rr, 0, Math.PI / 2); }
    pts.push([0, comp / 2]);
    return pts.map(function (q) {
      var u = q[0], v = q[1];
      if (abre === 'esq') return [u, info.zc + v];
      if (abre === 'dir') return [w - u, info.zc + v];
      if (abre === 'base') return [info.xc + v, u];
      return [info.xc + v, h - u]; // topo
    });
  }

  // ---------------- marmoraria: pedras, cubas, cooktops (medidas usuais de mercado; confira o manual do modelo)
  var PEDRAS = {
    'branco-prime': { nome: 'Quartzo Branco Prime', cor: '#efeeea' }, 'branco-paraná': { nome: 'Granito Branco Paraná', cor: '#d9d4cb' },
    'branco-itaunas': { nome: 'Granito Branco Itaúnas', cor: '#e4e1da' }, 'cinza-andorinha': { nome: 'Granito Cinza Andorinha', cor: '#a7a6a2' },
    'cinza-corumba': { nome: 'Granito Cinza Corumbá', cor: '#8e8d89' }, 'preto-sao-gabriel': { nome: 'Granito Preto São Gabriel', cor: '#2a2a2b' },
    'preto-absoluto': { nome: 'Granito Preto Absoluto', cor: '#1d1d1e' }, 'verde-ubatuba': { nome: 'Granito Verde Ubatuba', cor: '#2f3a33' },
    'marrom-cafe': { nome: 'Granito Marrom Café Imperial', cor: '#4a3426' }, 'carrara': { nome: 'Mármore Carrara', cor: '#ecebe8' },
    'travertino': { nome: 'Mármore Travertino', cor: '#d8c7aa' }, 'quartzo-cinza': { nome: 'Quartzo Cinza Concreto', cor: '#9a9894' },
    'quartzo-preto': { nome: 'Quartzo Preto Stellar', cor: '#26262a' }, 'nanoglass': { nome: 'Nanoglass Branco', cor: '#f6f6f4' },
    'porcelanato': { nome: 'Porcelanato (lâmina)', cor: '#e2dfd8' }, 'silestone': { nome: 'Quartzo Calacatta', cor: '#f1efea' }
  };
  var BORDAS_PEDRA = { reta: 'Reta simples', meia: 'Meia-esquadria com saia', boleada: 'Boleada', chanfro: 'Chanfrada' };
  var CUBAS = {
    inox40: { nome: 'Cuba inox de embutir 40 × 34', tipo: 'embutir', largura: 400, profundidade: 340, altura: 170 },
    inox50: { nome: 'Cuba inox de embutir 50 × 40', tipo: 'embutir', largura: 500, profundidade: 400, altura: 200 },
    inox56: { nome: 'Cuba inox de embutir 56 × 34', tipo: 'embutir', largura: 560, profundidade: 340, altura: 170 },
    gourmet70: { nome: 'Cuba gourmet inox 70 × 45', tipo: 'embutir', largura: 700, profundidade: 450, altura: 220 },
    dupla80: { nome: 'Cuba dupla inox 80 × 43', tipo: 'embutir', largura: 800, profundidade: 430, altura: 180 },
    sobrepor80: { nome: 'Cuba de sobrepor inox 80 × 50 (com escorredor)', tipo: 'sobrepor', largura: 800, profundidade: 500, altura: 140 },
    esculpida: { nome: 'Cuba esculpida na pedra 60 × 40', tipo: 'esculpida', largura: 600, profundidade: 400, altura: 120 },
    loucaEmbutir: { nome: 'Cuba de louça de embutir oval 48 × 36', tipo: 'embutir', largura: 480, profundidade: 360, altura: 180 },
    loucaSemi: { nome: 'Cuba de louça semiencaixe 55 × 45', tipo: 'semiencaixe', largura: 550, profundidade: 450, altura: 180 },
    apoioRedonda: { nome: 'Cuba de apoio redonda Ø 40', tipo: 'apoio', largura: 400, profundidade: 400, altura: 140 },
    apoioRet: { nome: 'Cuba de apoio retangular 50 × 37', tipo: 'apoio', largura: 500, profundidade: 370, altura: 130 }
  };
  var COOKTOPS = {
    c2: { nome: 'Cooktop 2 bocas (recorte 27 × 47)', larguraRec: 270, profRec: 470, altura: 60 },
    c4: { nome: 'Cooktop 4 bocas (recorte 56 × 49)', larguraRec: 560, profRec: 490, altura: 70 },
    c5: { nome: 'Cooktop 5 bocas (recorte 72 × 49)', larguraRec: 720, profRec: 490, altura: 70 },
    ind4: { nome: 'Cooktop de indução 4 zonas (recorte 56 × 49)', larguraRec: 560, profRec: 490, altura: 60 }
  };
  var ACESSORIOS_BANCADA = { lixeira: { nome: 'Lixeira embutida na bancada Ø 25', d: 250, prof: 350 }, tomada: { nome: 'Tomada de bancada (torre retrátil) Ø 60', d: 60, prof: 230 }, passafio: { nome: 'Passa-fio Ø 60', d: 60, prof: 40 }, dispenser: { nome: 'Dispenser de detergente Ø 35', d: 35, prof: 150 } };
  function circulo(cx, cy, r, n) { var pts = []; for (var q = 0; q < (n || 24); q++) { var a = 2 * Math.PI * q / (n || 24); pts.push([Math.round((cx + Math.cos(a) * r) * 10) / 10, Math.round((cy + Math.sin(a) * r) * 10) / 10]); } return pts; }

  var COMPOSICOES = {
    estante_balcao: 'Estante + balcão',
    portas_nichos: 'Portas + nichos',
    rack_painel: 'Rack + painel',
    balcao_aereo: 'Balcão + aéreo',
    estante_molduras: 'Estante com molduras',
    nichos_arco: 'Nichos em arco',
    espelho_arco: 'Espelho em arco + nichos',
    torre_geladeira: 'Torre de geladeira + torre quente'
  };

  var MATERIAIS_PADRAO = {
    frente: { id: 'duratex-carvalho-hanover', nome: 'Carvalho Hanover', marca: 'Duratex', cor: '#b68962', veio: true, tex: 'duratex/carvalho-hanover.jpg', texturaLargura: 1850 },
    caixa: { id: 'duratex-carvalho-hanover', nome: 'Carvalho Hanover', marca: 'Duratex', cor: '#b68962', veio: true, tex: 'duratex/carvalho-hanover.jpg', texturaLargura: 1850 },
    caixaInterna: { id: 'gen-branco', nome: 'Branco TX', marca: 'Genérico', cor: '#f2f1ec', veio: false, texturaLargura: 1200 },
    fundo: { id: 'gen-hdf-branco', nome: 'HDF Branco', marca: 'Genérico', cor: '#ecebe6', veio: false, texturaLargura: 1200 },
    gaveta: { id: 'gen-branco', nome: 'Branco TX', marca: 'Genérico', cor: '#f2f1ec', veio: false, texturaLargura: 1200 },
    fundoGaveta: { id: 'gen-hdf-branco', nome: 'HDF Branco', marca: 'Genérico', cor: '#ecebe6', veio: false, texturaLargura: 1200 }
  };
  // ripado: sobre chapa (ripas coladas), vazado (ripas num quadro, com vão aberto) ou muxarabi (grade cruzada no quadro)
  var RIPA_MODELOS = ['sobre', 'vazado', 'muxarabi', 'canelado', 'veneziana'];
  var RIPA_PERFIS = { reto: 'reto', boleado: 'boleado (cantos arredondados)', chanfrado: 'chanfrado 45°', meiacana: 'meia-cana' };
  // medidas de mercado (largura × espaço, mm)
  var RIPA_PRONTAS = [[15, 5], [18, 5], [20, 10], [18, 18], [30, 20], [36, 18], [40, 20], [50, 50], [90, 90], [100, 6], [150, 10]];
  // painel canelado: usinado na própria chapa (perfis de catálogo, relevo de 4,8 mm)
  var CANELADOS = {
    roma: { nome: 'Roma', desc: 'meia-cana em relevo, 12 mm' },
    grappa: { nome: 'Grappa', desc: 'cordão de 6 mm a cada 24 mm' },
    milano: { nome: 'Milano', desc: 'côncavo, 17 mm' },
    asolo: { nome: 'Asolo', desc: 'friso quadrado 5 / 5 mm' },
    venezia: { nome: 'Venezia', desc: 'cordões de 4,2 mm' },
    firenze: { nome: 'Firenze', desc: 'dente de serra, 25 mm' }
  };
  // perfil (u ao longo da largura, d = relevo para fora da chapa, mínimo 0,8)
  function perfilCanelado(nome, W) {
    var pts = [], base = 0.8, alt = 4, u, k, n;
    function arco(u0, larg, convexo) { for (k = 0; k <= 6; k++) { var a = Math.PI * k / 6; var d = Math.sin(a) * Math.min(alt, larg / 2); pts.push([u0 + larg * k / 6, base + (convexo ? d : alt - d)]); } }
    if (nome === 'asolo') { for (u = 0; u + 10 <= W; u += 10) { pts.push([u, base], [u + 2.5, base], [u + 2.5, base + alt], [u + 7.5, base + alt], [u + 7.5, base]); } }
    else if (nome === 'firenze') { for (u = 0; u + 25 <= W; u += 25) { pts.push([u, base], [u + 25, base + alt]); } }
    else if (nome === 'roma') { for (u = 0; u + 12 <= W; u += 12) arco(u, 12, true); }
    else if (nome === 'venezia') { for (u = 0; u + 8.4 <= W; u += 8.4) { arco(u, 4.2, true); pts.push([u + 8.4, base]); } }
    else if (nome === 'grappa') { for (u = 0; u + 24 <= W; u += 24) { pts.push([u, base]); arco(u + 9, 6, true); pts.push([u + 24, base]); } }
    else { for (u = 0; u + 18.7 <= W; u += 18.7) { arco(u, 17, false); pts.push([u + 18.7, base + alt]); } } // milano
    if (!pts.length || pts[pts.length - 1][0] < W) pts.push([W, base]);
    // sem pontos repetidos
    var out = [];
    pts.forEach(function (q) { var l = out[out.length - 1]; if (!l || Math.abs(l[0] - q[0]) > 0.05 || Math.abs(l[1] - q[1]) > 0.05) out.push([Math.round(q[0] * 10) / 10, Math.round(q[1] * 10) / 10]); });
    return out;
  }
  var ESTILOS_FRENTE = { lisa: 'Lisa', ripada: 'Ripada', moldura: 'Moldura', almofadada: 'Almofadada', vidro: 'Vidro', palhinha: 'Tela / palhinha' };
  // folha almofadada: rebaixo usinado (almofadas em linhas e colunas)
  var GRADES_ALMOFADA = { '1x1': [1, 1], '1x2': [1, 2], '2x2': [2, 2], '1x3': [1, 3], '2x4': [2, 4] };
  // vidros das portas em quadro de alumínio (cor aproximada; no SketchUp dá para pintar com a textura desejada)
  var VIDROS = {
    canelado: { nome: 'Vidro canelado 4 mm', cor: '#cfdde2' },
    incolor: { nome: 'Vidro incolor 4 mm', cor: '#dcebf0' },
    fume: { nome: 'Vidro fumê 4 mm', cor: '#7f8891' },
    bronze: { nome: 'Vidro bronze 4 mm', cor: '#a08c7c' },
    reflecta: { nome: 'Vidro reflecta prata 4 mm', cor: '#aab4ba' },
    jateado: { nome: 'Vidro jateado (acetinado) 4 mm', cor: '#e6ecee' },
    espelho: { nome: 'Espelho 4 mm', cor: '#bcd3dc' }
  };
  // telas das portas em quadro de MDF (palhinha e afins)
  var TELAS = {
    palhinha: { id: 'tela-palhinha', nome: 'Palhinha natural', marca: 'Tela', cor: '#d8c39a' },
    sintetica: { id: 'tela-sintetica', nome: 'Palhinha sintética', marca: 'Tela', cor: '#e3d5b4' },
    rattan: { id: 'tela-rattan', nome: 'Rattan sextavado', marca: 'Tela', cor: '#c4a175' },
    metalica: { id: 'tela-metalica', nome: 'Tela metálica', marca: 'Tela', cor: '#9aa2a9' },
    tecido: { id: 'tela-tecido', nome: 'Tecido / linho', marca: 'Tela', cor: '#d6cdc2' }
  };
  var TEMP_LED = { 2700: '#ffcf8a', 3000: '#ffd9a0', 4000: '#fff1d6', 6000: '#eef4ff' };
  var MATERIAIS_FIXOS = {
    metal: { nome: 'Metal', cor: '#9a9ea3' },
    vidro: { nome: 'Vidro canelado', cor: '#cfdde2' },
    tela: { nome: 'Palhinha natural', cor: '#d8c39a' },
    led: { nome: 'LED', cor: '#fff1d6' },
    aramado: { nome: 'Aramado cromado', cor: '#c3c7cc' },
    espelho: { nome: 'Espelho', cor: '#bcd3dc' },
    pedra: { nome: 'Pedra', cor: '#d9d6cf' },
    plastico: { nome: 'Plástico', cor: '#5b5b5b' }
  };

  // ------------------------------------------------------------------
  // Fábricas de seções / colunas / spec
  // ------------------------------------------------------------------
  function itensGaveta(n) {
    var it = [];
    for (var i = 0; i < n; i++) it.push({ tipo: 'gaveta', altura: null });
    return it;
  }

  // canto arredondado (planta, coordenadas da peça): quarto de círculo de raio r alinhado com a face das frentes,
  // recortado onde entraria no vão (fica só na frente da caixa ou no lugar da lateral)
  function cantoArredondado(r, T, Tf, direita) {
    var pts = [], n = 12, cy = r; // centro em (r, r) da peça (a peça começa em y = -Tf)
    for (var k = 0; k <= n; k++) {
      var a = Math.PI * 1.5 - (Math.PI / 2) * k / n; // de baixo (r, 0) até a esquerda (0, r)
      pts.push([Math.round((r + r * Math.cos(a)) * 10) / 10, Math.round((cy + r * Math.sin(a)) * 10) / 10]);
    }
    pts.push([T, r], [T, Tf], [r, Tf]);
    return direita ? pts.map(function (q) { return [Math.round((r - q[0]) * 10) / 10, q[1]]; }).reverse() : pts;
  }
  // retângulo com os dois cantos da frente (y = 0) arredondados
  function retanguloArredondado(w, d, r) {
    var pts = [], n = 10;
    r = Math.max(0, Math.min(r, w / 2, d / 2));
    for (var k = 0; k <= n; k++) { var a = Math.PI + (Math.PI / 2) * k / n; pts.push([Math.round((r + r * Math.cos(a)) * 10) / 10, Math.round((r + r * Math.sin(a)) * 10) / 10]); }
    for (k = 0; k <= n; k++) { var b = Math.PI * 1.5 + (Math.PI / 2) * k / n; pts.push([Math.round((w - r + r * Math.cos(b)) * 10) / 10, Math.round((r + r * Math.sin(b)) * 10) / 10]); }
    pts.push([w, d], [0, d]);
    return pts;
  }

  function novaSecao(tipo, extra) {
    var s = {
      tipo: tipo || 'portas',
      altura: null,           // altura de frente da faixa (mm) ou null = automática
      portas: 0,              // 0 = auto (1 por coluna; 2 se passar da largura máx.)
      dobradica: 'auto',      // auto | esq | dir
      itens: itensGaveta(3),  // gavetas (de baixo para cima)
      prateleiras: 1,
      interior: 'prateleiras', // prateleiras | cabideiro | vazio
      cestos: 3,              // temperos/fruteira
      baldes: 1,              // lixeira
      moldura: false,         // nicho com moldura frontal
      folhas: 0,              // portas de correr: 0 = automático, 2, 3 ou 4 folhas
      estilo: '',             // tipo de frente desta faixa (vazio = igual ao do móvel)
      frente2: '',            // '1' = usa a segunda cor das frentes
      coifa: { largura: 520, profundidade: 280, altura: 160, duto: 150 }, // coifa embutida (mm)
      eletro: { largura: 700, altura: 1800, profundidade: 700 } // geladeira: medidas do aparelho (mm)
    };
    if (tipo === 'gavetas') s.prateleiras = 0;
    var r = extra ? deepMerge(s, extra) : s;
    if (extra && typeof extra.gavetas === 'number' && !extra.itens) r.itens = itensGaveta(extra.gavetas);
    return r;
  }

  function novaColuna(largura, secoes) {
    return { largura: isNum(largura) && largura > 0 ? largura : null, secoes: secoes || [novaSecao('portas')] };
  }

  function specPadrao(tipo, ambiente) {
    tipo = TIPOS[tipo] ? tipo : 'balcao';
    var t = TIPOS[tipo];
    ambiente = AMBIENTES[ambiente] ? ambiente : (tipo === 'balcao' || tipo === 'aereo' || tipo === 'torre' || tipo === 'geladeira' ? 'cozinha' : (tipo === 'gabinete' ? 'banheiro' : 'seco'));
    var spec = {
      versao: 2,
      nome: t.nome,
      tipo: tipo,
      composicao: tipo === 'personalizado' ? 'estante_balcao' : null,
      ambiente: ambiente,
      comodo: comodoDoTipo(tipo, ambiente),
      L: t.L, D: t.D, H: t.H,
      elevacao: t.elevacao || 0,
      origemVolume: false,
      base: { tipo: t.base, altura: t.baseAltura || 100, recuo: 50 },
      rodaTeto: { ativo: false, altura: 50, recuo: 0 },
      passaFio: { ativo: false, diametro: 60 },
      topo: t.topo,
      travessaLargura: 100,
      esp: { caixa: 18, frente: 18, fundo: 6, gaveta: 15, fundoGaveta: 6 },
      fundo: { tipo: 'sobreposto', recuoEncaixe: 10, rasgo: 8 },
      frentes: { montagem: 'sobreposta', folga: 3, folgaTopo: t.folgaTopo, folgaEmbutida: 2, veio: 'vertical', estilo: 'lisa', vidroForma: '', ripa: { largura: 20, espaco: 10, espessura: 9, modelo: 'sobre', direcao: 'vertical', perfil: 'reto', muxarabi: 'cruzado', furo: 'quadrado', frenteMux: 'horizontal', difH: false, larguraH: 40, espacoH: 30, canelado: 'roma' } },
      puxador: { tipo: puxadorDoTipo(tipo), tamanho: 25, comprimento: 160, posicao: 'auto', passa: 25 },
      led: { ativo: false, local: 'base', posicao: 'fundo', tipo: 'embutido', temperatura: 4000 },
      larguraMax: Math.min(t.larguraMax, AMBIENTES[ambiente].larguraMax === 500 ? 500 : t.larguraMax),
      divisorias: 'par',      // cada | par | nenhuma (padrão: portas em par, divisória a cada par)
      gavetas: { corredica: 'telescopica' },
      prateleiras: { recuo: 20, folga: 1 },
      pedra: { ativa: false, espessura: 20, avancoFrente: 20, avancoLados: 0, cantos: false, raio: 50, material: 'branco-prime', borda: 'reta', saia: 40, rodabancada: 100, torneira: 'bancada', cooktop: { ativo: false, modelo: 'c4', centro: 0 }, acessorios: [] },
      cantos: { ativo: false, raio: 50 },
      cuba: { ativa: false, centro: Math.round(t.L / 2), largura: 500, profundidade: 400, origem: 'manual', fundo: 'sem', furo: 100, alturaFuro: 500, modelo: 'inox50', altura: 200, tipo: 'embutir' },
      chapa: { comprimento: 2750, largura: 1850, refilo: 10, serra: 4 },
      emendaAuto: true,
      caixaInternaBranca: true,   // interior (divisórias, prateleiras, base, travessas) em Branco TX; só as laterais aparentes no padrão
      codigo: 'M01',
      prancha: { folha: 'A4', visual: 'marce', unidade: 'cm', corCota: '#c0392b', corNumero: '#c0392b' },
      materiais: clone(MATERIAIS_PADRAO),
      colunas: []
    };
    spec.colunas = autoColunas(spec);
    return spec;
  }

  function aplicarTipo(spec, tipo) {
    var novo = specPadrao(tipo, spec.ambiente);
    ['materiais', 'chapa', 'esp', 'puxador', 'caixaInternaBranca', 'prancha', 'codigo'].forEach(function (k) { if (spec[k] !== undefined) novo[k] = clone(spec[k]); });
    // trocou o tipo e o puxador era o padrão do tipo antigo: vem o padrão do tipo novo (escolha dela fica)
    if (spec.puxador && spec.puxador.tipo === puxadorDoTipo(spec.tipo)) novo.puxador.tipo = puxadorDoTipo(tipo);
    novo.frentes.montagem = spec.frentes ? spec.frentes.montagem : novo.frentes.montagem;
    novo.frentes.veio = spec.frentes ? spec.frentes.veio : novo.frentes.veio;
    if (spec.origemVolume) {
      novo.L = spec.L; novo.D = spec.D; novo.H = spec.H; novo.elevacao = spec.elevacao; novo.origemVolume = true;
      if (novo.base.tipo === 'suspenso') novo.elevacao = spec.elevacao;
    }
    novo.cuba = clone(spec.cuba || novo.cuba);
    if (tipo !== 'balcao' && tipo !== 'gabinete') novo.cuba.ativa = false;
    novo.colunas = autoColunas(novo);
    return novo;
  }

  function normalizar(spec) {
    var tipo = spec && TIPOS[spec.tipo] ? spec.tipo : 'balcao';
    var base = specPadrao(tipo, spec && spec.ambiente);
    var s = deepMerge(base, spec || {});
    if (!Array.isArray(s.colunas) || !s.colunas.length) s.colunas = autoColunas(s);
    s.colunas = s.colunas.map(function (c) {
      var cc = deepMerge(novaColuna(null), c || {});
      if (!Array.isArray(cc.secoes) || !cc.secoes.length) cc.secoes = [novaSecao('portas')];
      cc.secoes = cc.secoes.map(function (sec) {
        var ns = novaSecao(sec && sec.tipo, sec);
        if (!Array.isArray(ns.itens) || !ns.itens.length) ns.itens = itensGaveta(3);
        ns.itens = ns.itens.map(function (it) { return { tipo: TIPOS_ITEM_GAVETA[it && it.tipo] ? it.tipo : 'gaveta', altura: it && isNum(it.altura) && it.altura > 0 ? it.altura : null, org: it && (it.org === 'talheres' || it.org === 'grade' || it.org === 'joias') ? it.org : '', uso: it && USOS_GAVETA[it.uso] ? it.uso : undefined }; });
        return ns;
      });
      return cc;
    });
    ['L', 'D', 'H', 'elevacao', 'travessaLargura', 'larguraMax'].forEach(function (k) { s[k] = num(s[k], base[k]); });
    // medidas que chegam como texto (projeto antigo ou importado do site) viram número
    Object.keys(s.esp || {}).forEach(function (k) { s.esp[k] = num(s.esp[k], base.esp[k]); });
    if (s.frentes) Object.keys(s.frentes).forEach(function (k) { if (/^folga/.test(k) && typeof s.frentes[k] === 'string') s.frentes[k] = num(s.frentes[k], base.frentes[k]); });
    s.colunas.forEach(function (cc) {
      if (typeof cc.largura === 'string') cc.largura = cc.largura.trim() === '' ? null : num(cc.largura, null);
      cc.secoes.forEach(function (sec) { if (typeof sec.altura === 'string') sec.altura = sec.altura.trim() === '' ? null : num(sec.altura, null); });
    });
    return s;
  }

  // ------------------------------------------------------------------
  // Distribuição automática de colunas
  // ------------------------------------------------------------------
  function nColunas(L, max) { return Math.max(1, Math.ceil((L - 0.5) / Math.max(150, max))); }

  function autoColunas(spec) {
    var t = TIPOS[spec.tipo] || TIPOS.balcao;
    var L = spec.L, H = spec.H;
    var n = nColunas(L, spec.larguraMax || t.larguraMax);
    var cols = [];
    var i;
    var P = t.prateleiras;
    function add(secoes, w) { cols.push(novaColuna(w || null, secoes)); }

    switch (spec.tipo) {
      case 'torre':
        for (i = 0; i < n; i++) add([
          novaSecao('gavetas', { altura: 520, gavetas: 2 }),
          novaSecao('forno', { altura: 620 }),
          novaSecao('micro', { altura: 450 }),
          novaSecao('portas', { prateleiras: 1 })
        ]);
        return cols;
      case 'gaveteiro':
        for (i = 0; i < n; i++) add([novaSecao('gavetas', { gavetas: 4 })]);
        return cols;
      case 'roupeiro':
        // o mais comum: portas na altura toda, em pares, com gavetas embaixo (por dentro) e o interior
        // variando de par em par: cabideiro + gavetas, vestidos longos com gavetas, gavetas + prateleiras
        var interiores = [
          [{ tipo: 'gavetas', qtd: 2 }, { tipo: 'cabideiro', uso: 'medio' }, { tipo: 'prateleiras' }],
          [{ tipo: 'gavetas', qtd: 2 }, { tipo: 'cabideiro', uso: 'alto' }],
          [{ tipo: 'gavetas', qtd: 3 }, { tipo: 'prateleiras' }]
        ];
        for (i = 0; i < n; i++) {
          var par = Math.floor(i / 2) % interiores.length;
          add([novaSecao('portas', { prateleiras: 3, interior: 'prateleiras', interno: JSON.parse(JSON.stringify(interiores[par])) })]);
        }
        return cols;
      case 'estante':
        for (i = 0; i < n; i++) add([novaSecao('nicho', { prateleiras: P })]);
        return cols;
      case 'rack':
        // porta de um lado, gavetas do outro e o meio aberto para os aparelhos
        if (n <= 2) { for (i = 0; i < n; i++) add([i === 0 ? novaSecao('portas', { prateleiras: 1 }) : novaSecao('gavetas', { itens: itensGaveta(2) })]); return cols; }
        for (i = 0; i < n; i++) add([i === Math.floor(n / 2) ? novaSecao('nicho', { prateleiras: 0 }) : (i < n / 2 ? novaSecao('portas', { prateleiras: 1 }) : novaSecao('gavetas', { itens: itensGaveta(2) }))]);
        return cols;
      case 'escrivaninha':
        // gaveteiro de um lado e vão livre para as pernas (mínimo 60 cm)
        add([novaSecao('gavetas', { itens: itensGaveta(3) })], Math.min(450, Math.max(350, Math.round(L * 0.32))));
        add([novaSecao('livre')]);
        return cols;
      case 'criado':
        // como no detalhe de mesa de cabeceira: 2 gavetas e nicho aberto em cima (~30% da altura)
        if (H >= 380) add([novaSecao('gavetas', { itens: itensGaveta(2) }), novaSecao('nicho', { altura: Math.round(Math.max(100, H * 0.3)), prateleiras: 0 })]);
        else add([novaSecao('gavetas', { itens: itensGaveta(H >= 520 ? 3 : 2) })]);
        return cols;
      case 'geladeira':
        add([novaSecao('geladeira', { altura: Math.max(1500, Math.min(H - 350, 1900)) }), novaSecao('basculante', { prateleiras: 0, interior: 'vazio' })]);
        return cols;
      case 'personalizado':
        return composicao(spec, spec.composicao || 'estante_balcao');
    }

    // balcão / aéreo / gabinete
    var cuba = spec.cuba && spec.cuba.ativa && (spec.tipo === 'balcao' || spec.tipo === 'gabinete');
    var largura = L / n;
    for (i = 0; i < n; i++) {
      var x0 = i * largura, x1 = (i + 1) * largura;
      var sobCuba = cuba && x1 > spec.cuba.centro - spec.cuba.largura / 2 && x0 < spec.cuba.centro + spec.cuba.largura / 2;
      add([novaSecao('portas', { prateleiras: sobCuba ? 0 : P, interior: sobCuba ? 'vazio' : 'prateleiras' })]);
    }
    if (spec.tipo === 'balcao' && n >= 4) {
      // um gaveteiro fora da área da cuba, à direita do centro
      var alvo = -1;
      for (i = Math.floor(n / 2); i < n; i++) {
        var c0 = i * largura, c1 = (i + 1) * largura;
        if (!(cuba && c1 > spec.cuba.centro - spec.cuba.largura / 2 - 50 && c0 < spec.cuba.centro + spec.cuba.largura / 2 + 50)) { alvo = i; break; }
      }
      if (alvo >= 0) cols[alvo].secoes = [novaSecao('gavetas', { itens: itensGaveta(H - (spec.base && spec.base.tipo !== 'suspenso' ? spec.base.altura : 0) > 820 ? 4 : 3) })];
    }
    return cols;
  }

  function composicao(spec, chave) {
    var L = spec.L, H = spec.H;
    var n = nColunas(L, spec.larguraMax || 900);
    var hBalcao = H > 1600 ? 750 : Math.round(H * 0.4);
    var cols = [], i;
    function add(s, w) { cols.push(novaColuna(w || null, s)); }
    switch (chave) {
      case 'portas_nichos':
        for (i = 0; i < n; i++) add(i % 2 === 0 ? [novaSecao('portas', { prateleiras: 3 })] : [novaSecao('nicho', { prateleiras: 4 })]);
        break;
      case 'rack_painel':
        for (i = 0; i < n; i++) add([novaSecao(i % 2 ? 'gavetas' : 'basculante', { altura: Math.min(550, Math.round(H * 0.3)), gavetas: 2, prateleiras: 0, interior: 'vazio' }), novaSecao('painel')]);
        break;
      case 'balcao_aereo':
        for (i = 0; i < n; i++) add([novaSecao('portas', { altura: 880, prateleiras: 1 }), novaSecao('painel', { altura: Math.max(300, H - 880 - 700) }), novaSecao('portas', { prateleiras: 1 })]);
        break;
      case 'estante_molduras':
        for (i = 0; i < n; i++) add([novaSecao('portas', { altura: hBalcao, prateleiras: 1 }), novaSecao('nicho', { prateleiras: 3, moldura: true })]);
        break;
      case 'nichos_arco':
        for (i = 0; i < n; i++) add([novaSecao('portas', { altura: hBalcao, prateleiras: 1 }), novaSecao('arco', { prateleiras: 3 })]);
        break;
      case 'espelho_arco':
        var wEsp = Math.min(900, Math.round(L / (n + 1)));
        add([novaSecao('espelho', { prateleiras: 0 })], wEsp);
        var n2 = Math.max(1, nColunas(L - wEsp, spec.larguraMax || 900));
        for (i = 0; i < n2; i++) add([novaSecao('portas', { altura: hBalcao, prateleiras: 1 }), novaSecao('arco', { prateleiras: 3 })]);
        break;
      case 'torre_geladeira':
        add([novaSecao('geladeira', { altura: Math.max(1500, Math.min(H - 350, 1900)) }), novaSecao('basculante', { prateleiras: 0, interior: 'vazio' })], 800);
        var n3 = Math.max(1, nColunas(L - 800, spec.larguraMax || 900));
        for (i = 0; i < n3; i++) add([novaSecao('gavetas', { altura: 520, gavetas: 2 }), novaSecao('forno', { altura: 620 }), novaSecao('micro', { altura: 450 }), novaSecao('portas', { prateleiras: 1 })]);
        break;
      default: // estante_balcao
        for (i = 0; i < n; i++) add([novaSecao('portas', { altura: hBalcao, prateleiras: 1 }), novaSecao('nicho', { prateleiras: 3 })]);
    }
    return cols;
  }

  // ------------------------------------------------------------------
  // Resolução de medidas
  // ------------------------------------------------------------------
  function resolverMedidas(itens, total, chave, minimo) {
    var fixo = 0, nAuto = 0;
    itens.forEach(function (it) { var v = it[chave]; if (isNum(v) && v > 0) fixo += v; else nAuto++; });
    var resto = total - fixo;
    var autoV = nAuto ? resto / nAuto : 0;
    var res = { medidas: [], erro: null };
    var n = itens.length;
    if (n && total < n * minimo) {
      // não cabe nem o mínimo em cada um: divide igual e acusa
      res.erro = 'pouco';
      itens.forEach(function () { res.medidas.push(total / n); });
      return res;
    }
    itens.forEach(function (it) { var v = it[chave]; res.medidas.push(isNum(v) && v > 0 ? v : autoV); });
    if (nAuto === 0 && Math.abs(resto) > 0.5) {
      var ult = res.medidas[n - 1] + resto;
      if (ult >= Math.max(minimo, 1.5 * minimo)) { res.medidas[n - 1] = ult; res.erro = 'soma'; }
      else { var f = total / fixo; res.medidas = res.medidas.map(function (v) { return v * f; }); res.erro = 'escala'; }
    } else if (nAuto > 0 && autoV < minimo) {
      // as fixas passam do total: as automáticas ficam com o mínimo e as fixas encolhem na proporção
      var f2 = (total - nAuto * minimo) / fixo;
      res.medidas = itens.map(function (it) { var v = it[chave]; return isNum(v) && v > 0 ? v * f2 : minimo; });
      res.erro = 'escala';
    }
    return res;
  }

  function dividirSobreApoios(a, b, apoios, maxLen) {
    var pedacos = [], ini = a, semApoio = false, guard = 0;
    while (b - ini > maxLen + 0.01 && guard++ < 50) {
      var cand = apoios.filter(function (s) { return s > ini + 50 && s - ini <= maxLen; });
      if (!cand.length) { semApoio = true; break; }
      var s = cand[cand.length - 1];
      pedacos.push([ini, s]); ini = s;
    }
    pedacos.push([ini, b]);
    return { pedacos: pedacos, semApoio: semApoio };
  }

  // Agrupa colunas em vãos conforme a regra de divisórias
  function agruparVaos(spec, xs, cubaCols) {
    var cols = spec.colunas;
    var grupos = [];
    function mesclavel(c) {
      return c.secoes.length === 1 && (c.secoes[0].tipo === 'portas' || c.secoes[0].tipo === 'correr');
    }
    // mesclar à mão: as duas colunas com as mesmas faixas (mesmo tipo e mesma altura), de portas, correr, nicho ou basculante
    function mesmasFaixas(a, b) {
      if (a.secoes.length !== b.secoes.length) return false;
      return a.secoes.every(function (sa, k) {
        var sb = b.secoes[k];
        return sa.tipo === sb.tipo && ['portas', 'correr', 'nicho', 'basculante'].indexOf(sa.tipo) >= 0 && (sa.altura || 0) === (sb.altura || 0);
      });
    }
    function mesmaConfig(a, b) {
      var sa = a.secoes[0], sb = b.secoes[0];
      return sa.tipo === sb.tipo && sa.interior === sb.interior && sa.prateleiras === sb.prateleiras;
    }
    function umaPorta(k) {
      var sc = cols[k].secoes[0];
      if (sc.tipo !== 'portas') return true;
      if (sc.portas > 0) return sc.portas === 1;
      return xs[k + 1] - xs[k] <= Math.min(spec.larguraMax || 600, 600) + 1;
    }
    var i = 0;
    while (i < cols.length) {
      var g = [i];
      // cada coluna pode escolher a divisória à direita: 'unir' (tira, mescla o interno sem mudar as portas),
      // 'manter' (sempre tem) ou automática (segue a regra geral cada/par/nenhuma)
      var lim = spec.divisorias === 'par' ? 2 : (spec.divisorias === 'nenhuma' ? 99 : 1);
      while (i + g.length < cols.length) {
        var ult = cols[g[g.length - 1]], j = i + g.length;
        var escolha = ult.divisoria || 'auto';
        if (escolha === 'manter' || cubaCols[j] !== cubaCols[i]) break;
        if (escolha === 'unir' && mesmasFaixas(ult, cols[j])) { g.push(j); continue; }
        if (!mesclavel(ult) || !mesclavel(cols[j])) break;
        // par automático só junta colunas de uma porta cada (com 2 portas na coluna, a do meio ficaria sem onde fixar)
        if (lim === 2 && (!umaPorta(g[g.length - 1]) || !umaPorta(j))) break;
        if (g.length < lim && mesmaConfig(cols[i], cols[j])) g.push(j); else break;
      }
      grupos.push(g);
      i += g.length;
    }
    return grupos;
  }

  // ------------------------------------------------------------------
  // Fábrica de peças e conjuntos
  // ------------------------------------------------------------------
  function criarFabrica(spec) {
    var lista = [], conjuntos = [], seq = 0, seqC = 0;
    function matInfo(k) { return spec.materiais[k] || MATERIAIS_FIXOS[k] || { veio: false }; }
    function chapa(o) {
      if (!(o.dx > 0.05 && o.dy > 0.05 && o.dz > 0.05)) return null;
      var tam = { x: o.dx, y: o.dy, z: o.dz };
      var eixos = ['x', 'y', 'z'].filter(function (a) { return a !== o.eixoEsp; });
      var mat = matInfo(o.mat);
      var eixoC = (mat.veio && o.veio && o.veio !== o.eixoEsp) ? o.veio : (tam[eixos[0]] >= tam[eixos[1]] ? eixos[0] : eixos[1]);
      var eixoL = eixos[0] === eixoC ? eixos[1] : eixos[0];
      var fitaC = 0, fitaL = 0;
      (o.fitas || []).forEach(function (a) { if (a === eixoC) fitaC++; else if (a === eixoL) fitaL++; });
      var p = {
        id: 'P' + (++seq), nome: o.nome, grupo: o.grupo, mat: o.mat, cortavel: true,
        x: r1(o.x), y: r1(o.y), z: r1(o.z), dx: r1(o.dx), dy: r1(o.dy), dz: r1(o.dz),
        corte: { c: r1(tam[eixoC]), l: r1(tam[eixoL]), e: r1(tam[o.eixoEsp]) },
        eixoEsp: o.eixoEsp, eixoVeio: eixoC,
        veio: !!mat.veio, fitaC: Math.min(2, fitaC), fitaL: Math.min(2, fitaL),
        vao: isNum(o.vao) ? o.vao : null, col: isNum(o.col) ? o.col : null, secao: isNum(o.secao) ? o.secao : null,
        conj: o.conj || null, forma: o.forma || null, obs: o.obs || '', meta: o.meta || null
      };
      lista.push(p);
      return p;
    }
    function objeto(o) {
      if (!(o.dx > 0.05 && o.dy > 0.05 && o.dz > 0.05)) return null;
      var p = {
        id: 'P' + (++seq), nome: o.nome, grupo: o.grupo || 'ferragem', mat: o.mat, cortavel: false,
        x: r1(o.x), y: r1(o.y), z: r1(o.z), dx: r1(o.dx), dy: r1(o.dy), dz: r1(o.dz),
        corte: null, veio: false, fitaC: 0, fitaL: 0,
        vao: isNum(o.vao) ? o.vao : null, col: isNum(o.col) ? o.col : null, secao: isNum(o.secao) ? o.secao : null,
        conj: o.conj || null, forma: o.forma || null, obs: o.obs || '', meta: o.meta || null
      };
      if (o.biblio) p.biblio = o.biblio;
      if (o.canelado) p.canelado = o.canelado;
      if (o.trocaPorBib) p.trocaPorBib = o.trocaPorBib;
      lista.push(p);
      return p;
    }
    function conjunto(o) {
      var c = { id: 'C' + (++seqC), nome: o.nome, tipo: o.tipo, pivot: o.pivot || null, eixo: o.eixo || null,
        angulo: o.angulo || 0, curso: o.curso || 0, pai: o.pai || null, requer: o.requer || null, segue: !!o.segue, vao: o.vao, col: o.col, secao: o.secao };
      conjuntos.push(c);
      return c.id;
    }
    return { chapa: chapa, objeto: objeto, conjunto: conjunto, lista: lista, conjuntos: conjuntos };
  }

  // ------------------------------------------------------------------
  // Regras das ferragens (tabela editável: ferragens_regras.json). O Ruby lê o arquivo do plugin e a
  // cópia da Laís e entrega aqui com definirRegras; sem isso valem as regras abaixo (iguais ao arquivo).
  // ------------------------------------------------------------------
  var REGRAS_PADRAO = {
    versao: 1,
    dobradicas: {
      quantidadePorAltura: [{ ate: 900, quantidade: 2 }, { ate: 1600, quantidade: 3 }, { ate: 2000, quantidade: 4 }, { ate: null, quantidade: 5 }],
      distanciaDasPontas: 100,
      distanciaDoTopoComCava: 140,
      pesoPorDobradicaKg: 4,
      portaLargaAcimaDe: 600,
      maximoPorPorta: 6,
      basculante: [{ ate: 900, quantidade: 2 }, { ate: null, quantidade: 3 }],
      tipoPorMontagem: { sobreposta: 'reta', meiaSobreposta: 'curva', embutida: 'superCurva' }
    },
    corredicas: {
      comprimentos: [250, 300, 350, 400, 450, 500, 550],
      folgaFundo: 10
    },
    // puxador de cada tipo de móvel novo (o padrão da Laís); o que ela escolher no móvel continua valendo
    puxadores: {
      porTipoDeMovel: { balcao: 'cava', gaveteiro: 'cava', aereo: 'passante', torre: 'perfil', geladeira: 'perfil', gabinete: 'perfil', rack: 'toque' },
      outros: 'cava'
    }
  };
  var TIPOS_DOBRADICA = ['reta', 'curva', 'superCurva'];
  // faixas "até X mm → N": em ordem crescente, a última sem limite; quantidade inteira de 1 a 8
  function faixasOk(lista, padrao) {
    if (!Array.isArray(lista) || !lista.length) return clone(padrao);
    var out = [];
    lista.forEach(function (f) {
      if (!f || typeof f !== 'object') return;
      var q = Math.round(num(f.quantidade, NaN));
      if (!isFinite(q)) return;
      var ate = f.ate === null || f.ate === undefined || f.ate === '' ? null : num(f.ate, NaN);
      if (ate !== null && !(ate > 0)) return;
      out.push({ ate: ate, quantidade: clamp(q, 1, 8) });
    });
    if (!out.length) return clone(padrao);
    out.sort(function (a, b) { return (a.ate === null ? Infinity : a.ate) - (b.ate === null ? Infinity : b.ate); });
    if (out[out.length - 1].ate !== null) out.push({ ate: null, quantidade: out[out.length - 1].quantidade });
    return out;
  }
  function pelaFaixa(lista, medida) {
    for (var i = 0; i < lista.length; i++) if (lista[i].ate === null || medida <= lista[i].ate) return lista[i].quantidade;
    return lista[lista.length - 1].quantidade;
  }
  // confere o que veio do arquivo: número fora do razoável volta para o padrão (o arquivo é editado à mão)
  function limparRegras(r) {
    var P = REGRAS_PADRAO.dobradicas, d = (r && typeof r === 'object' && r.dobradicas && typeof r.dobradicas === 'object') ? r.dobradicas : {};
    function med(v, pad, a, b) { var n = num(v, NaN); return isFinite(n) && n >= a && n <= b ? n : pad; }
    var tpm = {};
    Object.keys(P.tipoPorMontagem).forEach(function (k) {
      var v = d.tipoPorMontagem && d.tipoPorMontagem[k];
      tpm[k] = TIPOS_DOBRADICA.indexOf(v) >= 0 ? v : P.tipoPorMontagem[k];
    });
    return {
      versao: 1,
      dobradicas: {
        quantidadePorAltura: faixasOk(d.quantidadePorAltura, P.quantidadePorAltura),
        distanciaDasPontas: med(d.distanciaDasPontas, P.distanciaDasPontas, 40, 300),
        distanciaDoTopoComCava: med(d.distanciaDoTopoComCava, P.distanciaDoTopoComCava, 40, 400),
        pesoPorDobradicaKg: med(d.pesoPorDobradicaKg, P.pesoPorDobradicaKg, 1, 20),
        portaLargaAcimaDe: med(d.portaLargaAcimaDe, P.portaLargaAcimaDe, 200, 3000),
        maximoPorPorta: Math.round(med(d.maximoPorPorta, P.maximoPorPorta, 2, 8)),
        basculante: faixasOk(d.basculante, P.basculante),
        tipoPorMontagem: tpm
      },
      corredicas: limparCorredicas(r && typeof r === 'object' && r.corredicas && typeof r.corredicas === 'object' ? r.corredicas : {}),
      puxadores: limparPuxadores(r && typeof r === 'object' && r.puxadores && typeof r.puxadores === 'object' ? r.puxadores : {})
    };
  }
  // puxadores: só tipos que o plugin desenha sozinho (o "da minha biblioteca" precisa de um modelo escolhido)
  function puxadorValido(v) { return typeof v === 'string' && v !== 'meu' && Object.prototype.hasOwnProperty.call(PUXADORES, v); }
  function limparPuxadores(x) {
    var P = REGRAS_PADRAO.puxadores, por = {};
    Object.keys(TIPOS).forEach(function (t) {
      var v = x.porTipoDeMovel && x.porTipoDeMovel[t];
      if (puxadorValido(v)) por[t] = v;
      else if (P.porTipoDeMovel[t] && !(x.porTipoDeMovel && t in x.porTipoDeMovel)) por[t] = P.porTipoDeMovel[t];
    });
    return { porTipoDeMovel: por, outros: puxadorValido(x.outros) ? x.outros : P.outros };
  }
  function puxadorDoTipo(tipo) { var P = REGRAS.puxadores; return P.porTipoDeMovel[tipo] || P.outros; }
  // corrediças: só os comprimentos comerciais (mm, sem repetir, em ordem) e a folga do fundo
  function limparCorredicas(c) {
    var P = REGRAS_PADRAO.corredicas;
    var lista = Array.isArray(c.comprimentos) ? c.comprimentos.map(function (v) { return Math.round(num(v, NaN)); }).filter(function (v, i, l) { return v >= 150 && v <= 1000 && l.indexOf(v) === i; }) : [];
    lista.sort(function (a, b) { return a - b; });
    var f = num(c.folgaFundo, NaN);
    return { comprimentos: lista.length ? lista : P.comprimentos.slice(), folgaFundo: isFinite(f) && f >= 0 && f <= 60 ? f : P.folgaFundo };
  }
  var REGRAS = limparRegras(REGRAS_PADRAO);
  function definirRegras(r) { REGRAS = limparRegras(r || REGRAS_PADRAO); return clone(REGRAS); }
  function regrasFerragens() { return clone(REGRAS); }

  // Quantidade de dobradiças pela tabela: a regra da altura; se o peso pedir mais (caneco 35 mm aguenta
  // com folga ~4 kg por dobradiça), vale o peso; porta larga ganha mais uma, pela alavanca.
  function dobradicasPelaRegra(altura, largura, pesoKg) {
    var R = REGRAS.dobradicas;
    var n = pelaFaixa(R.quantidadePorAltura, altura);
    if (pesoKg) n = Math.max(n, Math.ceil(pesoKg / R.pesoPorDobradicaKg));
    if (largura > R.portaLargaAcimaDe) n++;
    return Math.min(n, R.maximoPorPorta);
  }
  function nDobradicas(altura, largura, pesoKg) {
    // porta baixa não comporta tantas: cada dobradiça ocupa ~85 mm de altura (caneco + base + folga)
    var cabe = Math.max(1, Math.floor((altura - 60) / 85) + 1);
    return Math.max(1, Math.min(dobradicasPelaRegra(altura, largura, pesoKg), cabe));
  }
  // Confere as dobradiças de um móvel já calculado contra a tabela (usado nos testes e no Autoteste):
  // quantidade pela altura, centro da 1ª e da última a 10 cm das pontas (ou menos, em porta baixa),
  // as do meio distribuídas por igual, e o tipo (reta, curva, super curva) da tabela.
  function conferirDobradicas(M) {
    var R = REGRAS.dobradicas, out = [];
    var portas = (M.pecas || []).filter(function (p) { return p.meta && p.meta.tipo === 'porta' && p.conj; });
    var canecos = (M.pecas || []).filter(function (p) { return /\(caneco\)$/.test(p.nome); });
    var tipos = Object.keys(R.tipoPorMontagem).map(function (k) { return R.tipoPorMontagem[k]; });
    var falhas = [];
    portas.forEach(function (pt) {
      var cs = canecos.filter(function (c) { return c.conj === pt.conj; }).map(function (c) { return c.z + c.dz / 2; }).sort(function (a, b) { return a - b; });
      var h = pt.dz, nome = 'porta de ' + fmtCm(h) + ' (coluna ' + ((pt.col || 0) + 1) + ')';
      if (!cs.length) return; // porta de vidro: dobradiça do perfil de alumínio
      var cabe = Math.max(1, Math.floor((h - 60) / 85) + 1);
      var minimo = Math.min(pelaFaixa(R.quantidadePorAltura, h), R.maximoPorPorta, cabe);
      if (cs.length !== pt.meta.nDobradicas) falhas.push(nome + ': ' + cs.length + ' desenhadas, ' + pt.meta.nDobradicas + ' na lista');
      if (cs.length < minimo) falhas.push(nome + ': ' + cs.length + ' dobradiças, a tabela pede ' + minimo);
      var dBaixo = cs[0] - pt.z, dCima = pt.z + h - cs[cs.length - 1];
      var limCima = Math.max(R.distanciaDasPontas, R.distanciaDoTopoComCava);
      if (cs.length > 1 && (dBaixo > R.distanciaDasPontas + 0.6 || dBaixo < 34)) falhas.push(nome + ': dobradiça de baixo a ' + fmtNum(dBaixo / 10, 1) + ' cm da ponta');
      if (cs.length > 1 && (dCima > limCima + 0.6 || dCima < 39)) falhas.push(nome + ': dobradiça de cima a ' + fmtNum(dCima / 10, 1) + ' cm da ponta');
      for (var i = 2; i < cs.length; i++) if (Math.abs((cs[i] - cs[i - 1]) - (cs[1] - cs[0])) > 1) { falhas.push(nome + ': dobradiças do meio fora do lugar'); break; }
      if (tipos.indexOf(pt.meta.hinge) < 0) falhas.push(nome + ': tipo ' + pt.meta.hinge + ' fora da tabela');
    });
    out.push({ nome: 'dobradiças pela tabela (quantidade, 10 cm das pontas, tipo)', ok: !falhas.length,
      detalhe: falhas.length ? falhas.slice(0, 4).join(' | ') : (portas.length ? portas.length + ' porta(s) conferida(s)' : 'sem portas de abrir') });
    return out;
  }
  // Confere as corrediças das gavetas: comprimento comercial da tabela, cabe com a folga do fundo e é
  // o maior que cabe (não sobra um tamanho inteiro de profundidade sem uso).
  function conferirCorredicas(M) {
    var C = REGRAS.corredicas, falhas = [], pu = (M.dims || {}).profUtil;
    var trilhos = (M.pecas || []).filter(function (p) { return /^Corrediça (telescópica \(perfil fixo\)|oculta \(trilho fixo\))$/.test(p.nome); });
    trilhos.forEach(function (p) {
      var len = Math.round(p.dy), nome = p.nome.replace(/ \(.*\)$/, '') + ' de ' + len + ' mm (coluna ' + ((p.col || 0) + 1) + ')';
      if (C.comprimentos.indexOf(len) < 0) falhas.push(nome + ': fora da tabela (' + C.comprimentos.join(', ') + ')');
      if (isNum(pu) && p.y + len + C.folgaFundo > pu + 0.6) falhas.push(nome + ': não cabe com ' + C.folgaFundo + ' mm de folga no fundo');
      var maior = C.comprimentos.filter(function (v) { return v > len; })[0];
      if (isNum(pu) && maior && p.y + maior + C.folgaFundo <= pu - 0.6) falhas.push(nome + ': cabia a de ' + maior + ' mm');
    });
    (M.ferragens || []).forEach(function (f) {
      var m = /^Corrediça .* (\d+) mm \(par\)$/.exec(f.item || '');
      if (m && C.comprimentos.indexOf(+m[1]) < 0) falhas.push('lista de compras: ' + f.item + ' fora da tabela');
    });
    return [{ nome: 'corrediças pela tabela (comprimento comercial, folga de ' + C.folgaFundo + ' mm no fundo, a maior que cabe)', ok: !falhas.length,
      detalhe: falhas.length ? falhas.slice(0, 4).join(' | ') : (trilhos.length ? trilhos.length + ' corrediça(s) conferida(s)' : 'sem gavetas') }];
  }
  // Puxadores salientes (alça, barra, botão, da biblioteca) de frentes diferentes a menos de 2 cm um do
  // outro: um par de colunas por aviso. Perfis contínuos (testeira, perfil puxador) são assim de propósito.
  function conflitosPuxadores(pecas) {
    var pxs = (pecas || []).filter(function (p) { return p.grupo === 'ferragem' && p.conj && /^Puxador /.test(p.nome); });
    var vistos = {}, out = [];
    for (var a = 0; a < pxs.length; a++) for (var b = a + 1; b < pxs.length; b++) {
      var A = pxs[a], B = pxs[b];
      if (A.conj === B.conj || Math.abs(A.y - B.y) > 30) continue;
      var vao = Math.max(B.x - (A.x + A.dx), A.x - (B.x + B.dx), B.z - (A.z + A.dz), A.z - (B.z + B.dz));
      if (vao >= 20) continue;
      var cA = (A.col || 0) + 1, cB = (B.col || 0) + 1, chave = Math.min(cA, cB) + '-' + Math.max(cA, cB);
      if (vistos[chave]) continue;
      vistos[chave] = true;
      out.push({ colA: Math.min(cA, cB), colB: Math.max(cA, cB), vao: Math.round(vao * 10) / 10 });
    }
    return out;
  }
  function conferirPuxadores(M) {
    var c = conflitosPuxadores(M.pecas);
    return [{ nome: 'puxadores sem encostar no da frente vizinha', ok: !c.length,
      detalhe: c.length ? c.map(function (x) { return 'colunas ' + x.colA + ' e ' + x.colB + ' (' + fmtNum(x.vao / 10, 1) + ' cm)'; }).slice(0, 4).join(' | ') : 'puxador ' + (PUXADORES[(M.spec && M.spec.puxador || {}).tipo] || '').toLowerCase() }];
  }
  function nDobradicasBasculante(largura) { return pelaFaixa(REGRAS.dobradicas.basculante, largura); }
  // peso aproximado da porta (kg): MDF ~750 kg/m³; vidro 4 mm ~10 kg/m²; quadro de alumínio ~0,6 kg/m
  function pesoPorta(w, h, esp, estiloF) {
    if (estiloF === 'vidro') return (w * h / 1e6) * 10 + 2 * (w + h) / 1000 * 0.6;
    return (w * h * esp / 1e9) * 750;
  }

  // ------------------------------------------------------------------
  // Cálculo principal
  // ------------------------------------------------------------------
  function calcular(specIn) {
    var spec = normalizar(specIn);
    var avisos = [];
    function erro(msg, ref) { avisos.push({ nivel: 'erro', msg: msg, ref: ref || null }); }
    function aviso(msg, ref) { avisos.push({ nivel: 'aviso', msg: msg, ref: ref || null }); }
    function info(msg, ref) { avisos.push({ nivel: 'info', msg: msg, ref: ref || null }); }
    function dica(msg, ref) { avisos.push({ nivel: 'dica', msg: msg, ref: ref || null }); }

    var L = spec.L, D = spec.D, H = spec.H;
    var T = spec.esp.caixa, Tf = spec.esp.frente, F = spec.esp.fundo;
    var Tg = spec.esp.gaveta, Fg = spec.esp.fundoGaveta;
    var fr = spec.frentes, g = fr.folga;
    var pux = deepMerge({ tipo: 'cava', tamanho: 25, comprimento: 160, posicao: 'auto', passa: 25 }, spec.puxador || {});
    // ferragem da minha biblioteca (.skp): precisa de id e das 3 medidas (mm, da maior para a menor)
    function bibOk(b) { return b && b.id && b.medidas && b.medidas.length === 3 && b.medidas.every(function (v) { return +v > 0; }) ? b : null; }
    // cuba / cooktop do fabricante (.skp da biblioteca): medidas reais do bloco; o recorte desconta a aba
    function itemDaBib(b, cat) {
      var md = b.medidas.map(Number), nm = (b.nome || '') + (b.marca ? ' · ' + b.marca : '');
      if (cat === 'cooktop') { var aba2 = +b.folga > 0 ? +b.folga : 30; return { nome: nm + ' (recorte ' + Math.round(md[0] - 2 * aba2) + ' × ' + Math.round(md[1] - 2 * aba2) + ')', largura: md[0], profundidade: md[1], altura: md[2], larguraRec: md[0] - 2 * aba2, profRec: md[1] - 2 * aba2 }; }
      var t = /apoio/i.test(b.nome) ? 'apoio' : (/sobrepor/i.test(b.nome) ? 'sobrepor' : (/semi/i.test(b.nome) ? 'semiencaixe' : (/esculp/i.test(b.nome) ? 'esculpida' : 'embutir')));
      var aba = t === 'apoio' || t === 'esculpida' ? 0 : (+b.folga > 0 ? +b.folga : (t === 'sobrepor' ? 20 : 15));
      // cuba: as duas maiores medidas são a boca; a menor é a altura (cuba de apoio alta: a menor segue sendo a altura)
      return { nome: nm, tipo: t, largura: md[0], profundidade: md[1], altura: md[2], aba: aba };
    }
    function bibDe(b, extra) { var o = { id: b.id, encaixe: b.encaixe === 'esticar' ? 'esticar' : 'real', virar: !!b.virar }; for (var k in extra) o[k] = extra[k]; return o; }
    if (pux.tipo === 'meu' && !bibOk(pux.bib)) { info('Puxador da biblioteca: escolha um modelo (aba Detalhes). Enquanto isso, o desenho usa alça.'); pux.tipo = 'alca'; }
    // esticar só vale para perfil (comprimento >= 4x a segunda medida); kit com chapa de exemplo ou par de
    // corrediças viraria um bloco fora do lugar: fica o desenho da planê.mob (o Ruby faz a mesma conta)
    function bibPerfil(b, oque) {
      if (!b) return null;
      var m = b.medidas.map(Number).sort(function (x, y) { return y - x; });
      if (m[0] >= 4 * m[1]) return b;
      dica(oque + ' "' + b.nome + '" da biblioteca não tem forma de perfil (' + m.map(Math.round).join(' × ') + ' mm) e não dá para esticar na medida: o móvel usa o desenho da planê.mob. Anexe só o perfil do fabricante.');
      return null;
    }
    var bibCorr = spec.leve ? null : bibPerfil(bibOk((spec.gavetas || {})[spec.gavetas && spec.gavetas.corredica === 'oculta' ? 'bibOculta' : 'bibTelescopica']), 'Corrediça');
    var bibDob = spec.leve ? null : bibOk(fr.bibDobradica);
    var estilo = ESTILOS_FRENTE[fr.estilo] ? fr.estilo : 'lisa';
    var cantosArred = !!(spec.cantos && spec.cantos.ativo);
    var matFrenteAtual = 'frente'; // segunda cor das frentes: escolhida faixa a faixa
    var fechaduraAtual = false; // fechadura nas frentes da faixa
    var raioFrente = clamp(+(spec.frentes || {}).raioCanto || 0, 0, 200); // borda em arco: cantos das frentes arredondados
    // LED sob a bancada: as frentes de cima descem para abrir a faixa de luz
    var ledBancada = !!(spec.led && spec.led.ativo && spec.led.local === 'bancada');
    var folgaTopoF = ledBancada ? Math.max(fr.folgaTopo, 30) : fr.folgaTopo;
    var vidroTipo = VIDROS[(spec.frentes || {}).vidro] ? spec.frentes.vidro : 'canelado';
    var telaInfo = (spec.materiais && spec.materiais.tela) || TELAS.palhinha;
    var ripa = deepMerge({ largura: 20, espaco: 10, espessura: 9, modelo: 'sobre', direcao: 'vertical', perfil: 'reto', muxarabi: 'cruzado', furo: 'quadrado', frenteMux: 'horizontal', difH: false, larguraH: 40, espacoH: 30 }, fr.ripa || {});
    // ripas horizontais com medida própria (muxarabi): senão, iguais às verticais
    var lH = ripa.difH && ripa.larguraH > 4 ? ripa.larguraH : ripa.largura, eH = ripa.difH && ripa.espacoH > 1 ? ripa.espacoH : ripa.espaco;
    if (['cruzado', 'sobreposto', 'furado'].indexOf(ripa.muxarabi) < 0) ripa.muxarabi = 'cruzado';
    if (RIPA_MODELOS.indexOf(ripa.modelo) < 0) ripa.modelo = 'sobre';
    ripa.largura = Math.max(5, ripa.largura); ripa.espaco = Math.max(2, ripa.espaco); ripa.espessura = Math.max(4, ripa.espessura);
    // ripado sobre chapa aplica a espessura da ripa na frente; vazado e muxarabi ficam dentro do quadro (espessura da frente)
    // muxarabi sobreposto: duas camadas; se passarem da espessura do quadro, a da frente fica saliente
    function camadaMux() { return clamp(ripa.espessura, 4, 30); }
    function yAparDe(est) {
      if (est !== 'ripada') return est === 'moldura' ? 6 : 0;
      if (ripa.modelo === 'sobre') return ripa.espessura;
      if (ripa.modelo === 'canelado') return 4.8;
      if (ripa.modelo === 'muxarabi' && ripa.muxarabi === 'sobreposto') return Math.max(0, 2 * camadaMux() - spec.esp.frente);
      return 0;
    }
    var led = deepMerge({ ativo: false, local: 'base', posicao: 'fundo', tipo: 'embutido', temperatura: 4000 }, spec.led || {});
    if (pux.tipo === 'cava' && pux.cavaTipo === 'perfilJ') { pux = deepMerge(pux, { tipo: 'perfil' }); info('Cava com perfil J de alumínio: o perfil entra no lugar da borda da frente (a chapa fica 22 mm menor).'); }
    if (estilo === 'palhinha' && pux.tipo === 'cava') {
      pux = deepMerge(pux, { tipo: 'toque' });
      info('Frente com tela: o quadro de 70 mm não comporta cava usinada — as portas ficam com abertura por toque (gavetas lisas seguem com a cava escolhida em outro móvel; aqui escolha perfil, alça, barra ou botão).');
    }
    if (estilo === 'ripada' && pux.tipo === 'cava') {
      pux = deepMerge(pux, { tipo: 'toque' });
      info('Frente ripada: cava usinada não se aplica nas ripas — as frentes ficam com abertura por toque (ou escolha perfil, barra ou botão).');
    }
    var yApar = yAparDe(estilo); // espessura aplicada à frente
    // tipo de frente por faixa ou por coluna (ex.: uma porta de vidro no meio de portas com moldura)
    var estiloGlobal = estilo;
    function usarEstilo(c) {
      estilo = c && ESTILOS_FRENTE[c.estilo] ? c.estilo : estiloGlobal;
      yApar = yAparDe(estilo);
    }
    var embutida = fr.montagem === 'embutida';
    var usavelC = spec.chapa.comprimento - 2 * spec.chapa.refilo;
    var usavelL = spec.chapa.largura - 2 * spec.chapa.refilo;
    var fab = criarFabrica(spec);
    var tipo = spec.tipo;
    var amb = AMBIENTES[spec.ambiente] || AMBIENTES.seco;
    var matExt = 'caixa';
    var matInt = spec.caixaInternaBranca ? 'caixaInterna' : 'caixa';
    var aereoLike = tipo === 'aereo';

    var R = {
      spec: spec, pecas: fab.lista, conjuntos: fab.conjuntos, avisos: avisos, vaos: [], colunas: [], ok: false,
      dims: { L: L, D: D, H: H }, ferragens: [], elementos: [], eletros: [], resumo: {}, cuba: null
    };

    if (!(L >= 100)) { erro('Comprimento inválido (mínimo 100 mm).'); return fim(); }
    if (!(D >= 150)) { erro('Profundidade inválida (mínimo 150 mm).'); return fim(); }
    if (!(H >= 150)) { erro('Altura inválida (mínimo 150 mm).'); return fim(); }
    if (!(T >= 6 && T <= 40)) { erro('Espessura da caixaria fora do intervalo (6 a 40 mm).'); return fim(); }
    if (!spec.colunas.length) { erro('Nenhuma coluna definida.'); return fim(); }

    var bt = spec.base.tipo;
    var temBase = (bt === 'rodape' || bt === 'pes');
    var z0 = temBase ? Math.max(30, spec.base.altura) : 0;
    var hRT = spec.rodaTeto.ativo ? Math.max(10, spec.rodaTeto.altura) : 0;
    var zTop = H - hRT;
    var Hc = zTop - z0;
    if (Hc < 2 * T + 80) { erro('Altura da caixaria muito baixa (' + fmtMm(Hc) + '). Reduza rodapé/roda-teto ou aumente a altura.'); return fim(); }
    var fundoTipo = spec.fundo.tipo;
    var Dc = D - (fundoTipo === 'sobreposto' ? F : 0);
    var profUtil = fundoTipo === 'encaixado' ? D - spec.fundo.recuoEncaixe - F : Dc;
    var yInt = embutida ? Tf : 0;
    var topoTravessas = spec.topo === 'travessas';
    var frenteY0 = embutida ? 0 : -Tf;
    R.dims = { L: L, D: D, H: H, z0: z0, zTop: zTop, Hc: Hc, Dc: Dc, frenteY0: frenteY0, profUtil: profUtil, hRT: hRT };

    // --- colunas (larguras) ---
    var rc = resolverMedidas(spec.colunas, L, 'largura', 100);
    if (rc.erro === 'pouco') erro('O móvel é estreito demais para ' + spec.colunas.length + ' colunas (' + fmtMm(L) + '). Tire uma divisória.');
    if (rc.erro === 'escala') dica('As larguras das colunas passavam de ' + fmtMm(L) + ' e foram ajustadas na proporção.');
    if (rc.erro === 'soma') dica('Todas as colunas têm largura fixa: a última foi ajustada para fechar ' + fmtMm(L) + '.');
    var xs = [0];
    rc.medidas.forEach(function (w) { xs.push(xs[xs.length - 1] + w); });
    var nC = spec.colunas.length;

    // cuba
    if (spec.cuba && spec.cuba.bib && spec.cuba.bib.medidas && spec.cuba.bib.medidas.length === 3) { spec.cuba.largura = +spec.cuba.bib.medidas[0]; spec.cuba.profundidade = +spec.cuba.bib.medidas[1]; }
    else if (spec.cuba && CUBAS[spec.cuba.modelo]) { spec.cuba.largura = CUBAS[spec.cuba.modelo].largura; spec.cuba.profundidade = CUBAS[spec.cuba.modelo].profundidade; }
    var cubaAtiva = spec.cuba.ativa && (tipo === 'balcao' || tipo === 'gabinete' || tipo === 'personalizado');
    var cuba0 = spec.cuba.centro - spec.cuba.largura / 2, cuba1 = spec.cuba.centro + spec.cuba.largura / 2;
    var cubaCols = [];
    for (var ci = 0; ci < nC; ci++) cubaCols.push(!!(cubaAtiva && xs[ci + 1] > cuba0 + 1 && xs[ci] < cuba1 - 1));
    if (cubaAtiva) {
      R.cuba = { x0: cuba0, x1: cuba1, centro: spec.cuba.centro, prof: spec.cuba.profundidade, larg: spec.cuba.largura };
      if (cuba1 < 0 || cuba0 > L) aviso('A cuba está fora do comprimento do móvel.');
    }

    // --- vãos ---
    var grupos = agruparVaos(spec, xs, cubaCols);
    var nV = grupos.length;
    var calcoCanto = 0;
    if (cantosArred) {
      var rC0 = clamp(+spec.cantos.raio || 50, Tf + 10, Math.min(200, Dc / 2)), rMax0 = Tf + 10;
      for (var r0 = Tf + 10; r0 <= 200; r0++) { if (r0 - Math.sqrt(r0 * r0 - (r0 - Tf) * (r0 - Tf)) <= T) rMax0 = r0; else break; }
      calcoCanto = Math.max(0, Math.min(rC0, rMax0) - T);
    }
    var divs = [];
    var vaosM = [];
    // Divisória dupla (dica de marcenaria): entre um vão com corrediças (gavetas, aramados) e um vão com
    // prateleiras/dobradiças, uma chapa recebe os parafusos da corrediça e a outra os da prateleira e da
    // dobradiça (numa chapa só, os parafusos dos dois lados se encontram)
    function temCorredica(gr) {
      return spec.colunas[gr[0]].secoes.some(function (sc) { return ['gavetas', 'temperos', 'lixeira', 'fruteira'].indexOf(sc.tipo) >= 0 || (Array.isArray(sc.interno) && sc.interno.some(function (m) { return m.tipo === 'gavetas'; })); });
    }
    function temParafusoOutro(gr) {
      return spec.colunas[gr[0]].secoes.some(function (sc) { return ['portas', 'nicho', 'basculante', 'arco', 'forno', 'micro', 'correr'].indexOf(sc.tipo) >= 0; });
    }
    var duplaDir = grupos.map(function (gr, k) {
      if (k === grupos.length - 1 || spec.divisoriaDupla === false) return 0;
      var a = grupos[k], b = grupos[k + 1];
      if (temCorredica(a) && !temCorredica(b) && temParafusoOutro(b)) return 1;   // a 2ª chapa fica do lado de b
      if (temCorredica(b) && !temCorredica(a) && temParafusoOutro(a)) return -1;  // a 2ª chapa fica do lado de a
      return 0;
    });
    grupos.forEach(function (gr, vi) {
      var x0 = xs[gr[0]], x1 = xs[gr[gr.length - 1] + 1];
      var il = vi === 0 ? T : x0 + T / 2;
      var ir = vi === nV - 1 ? L - T : x1 - T / 2;
      if (vi > 0 && duplaDir[vi - 1] === 1) il += T;
      // canto arredondado: a curva passa um pouco da lateral na frente; nas colunas da ponta entra um calço
      // para corrediças e dobradiças não rasparem nela
      if (calcoCanto && vi === 0) il += calcoCanto;
      if (calcoCanto && vi === nV - 1) ir -= calcoCanto;
      if (duplaDir[vi] === -1) ir -= T;
      if (vi > 0) divs.push(x0);
      var col0 = spec.colunas[gr[0]];
      var vm = { idx: vi, x0: x0, x1: x1, il: il, ir: ir, larg: x1 - x0, largInt: ir - il,
        cuba: gr.some(function (c) { return cubaCols[c]; }),
        colunas: gr.map(function (c) { return { idx: c, x0: xs[c], x1: xs[c + 1] }; }), secoes: [] };
      if (vm.largInt < 80) erro('Coluna ' + (gr[0] + 1) + ' ficou com só ' + fmtMm(vm.largInt) + ' de largura interna.', { col: gr[0] });
      var secs = col0.secoes;
      var rs = resolverMedidas(secs, Hc, 'altura', 2 * T + 40);
      if (rs.erro === 'pouco') erro('Coluna ' + (gr[0] + 1) + ': faixas demais para a altura da caixaria (' + fmtMm(Hc) + ').', { col: gr[0] });
      if (rs.erro === 'escala') dica('Coluna ' + (gr[0] + 1) + ': as alturas das faixas passavam da caixaria e foram ajustadas na proporção.', { col: gr[0] });
      var zs = [z0];
      rs.medidas.forEach(function (h) { zs.push(zs[zs.length - 1] + h); });
      for (var j = 0; j < secs.length; j++) {
        var ib = j === 0 ? z0 + T : zs[j] + T / 2;
        var it = j === secs.length - 1 ? zTop - T : zs[j + 1] - T / 2;
        vm.secoes.push({ idx: j, tipo: secs[j].tipo, z0: zs[j], z1: zs[j + 1], ib: ib, it: it, alt: zs[j + 1] - zs[j], altInt: it - ib, cfg: secs[j] });
        if (it - ib < 60) erro('Coluna ' + (gr[0] + 1) + ', faixa ' + (j + 1) + ': altura interna de ' + fmtMm(it - ib) + ' é pequena demais.', { col: gr[0], secao: j });
      }
      vaosM.push(vm);
    });
    R.vaos = vaosM;
    R.colunas = spec.colunas.map(function (c, i) {
      var vm = null; vaosM.forEach(function (v) { v.colunas.forEach(function (cc) { if (cc.idx === i) vm = v; }); });
      return { idx: i, x0: xs[i], x1: xs[i + 1], larg: xs[i + 1] - xs[i], vao: vm ? vm.idx : null, cuba: cubaCols[i], secoes: vm ? vm.secoes : [] };
    });
    if (avisos.some(function (a) { return a.nivel === 'erro'; })) return fim();

    var cont = { portas: 0, gavetas: 0, basculantes: 0, prateleirasMoveis: 0, prateleirasFixas: 0,
      dobradicas: { reta: 0, curva: 0, superCurva: 0 }, corredicas: {}, corredicasOcultas: {}, puxadores: 0, puxadorPerfilMm: 0,
      pistoes: 0, cabideiroMm: 0, suportesCabideiro: 0, temperos: 0, lixeiras: [], fruteiras: 0, espelhoM2: 0, travessasCava: 0,
      ripas: 0, vidroM2: 0, perfilVidroMm: 0, ledMm: 0, botoes: 0 };

    // ================================================================
    // CAIXARIA
    // ================================================================
    var maxEmenda = spec.emendaAuto ? usavelC : 1e9;
    // nicho de geladeira (faixa de baixo): sem base, sem rodapé — o aparelho apoia no piso
    var semBase = vaosM.filter(function (v) { return v.secoes[0] && v.secoes[0].cfg && (['geladeira', 'livre', 'lavaloucas', 'fogao'].indexOf(v.secoes[0].cfg.tipo) >= 0); }).map(function (v) { return [v.il, v.ir]; });
    function tirarSemBase(pedacos) {
      var out = [];
      pedacos.forEach(function (pc) {
        var partes = [[pc[0], pc[1]]];
        semBase.forEach(function (sb) {
          var nv = [];
          partes.forEach(function (pt) {
            if (sb[1] <= pt[0] || sb[0] >= pt[1]) { nv.push(pt); return; }
            // sobras menores que 5 cm (a faixa sob a lateral) não viram peça: ficam só no corte errado
            if (sb[0] - pt[0] > 50) nv.push([pt[0], sb[0]]);
            if (pt[1] - sb[1] > 50) nv.push([sb[1], pt[1]]);
          });
          partes = nv;
        });
        out = out.concat(partes);
      });
      return out;
    }
    var baseDiv = dividirSobreApoios(0, L, divs, maxEmenda);
    if (semBase.length) baseDiv.pedacos = tirarSemBase(baseDiv.pedacos);
    baseDiv.pedacos.forEach(function (pc, k) {
      fab.chapa({ nome: baseDiv.pedacos.length > 1 ? 'Base ' + (k + 1) : 'Base', grupo: 'caixa', mat: aereoLike ? matExt : matInt, eixoEsp: 'z',
        x: pc[0], y: 0, z: z0, dx: pc[1] - pc[0], dy: Dc, dz: T, veio: 'x', fitas: ['x'],
        obs: baseDiv.pedacos.length > 1 ? 'Emenda sobre divisória' : (L > usavelC ? 'Peça de chapa emendada' : '') });
    });
    if (L > usavelC) {
      if (spec.emendaAuto && !baseDiv.semApoio) info('Base com ' + fmtCm(L) + ' passa do comprimento útil da chapa (' + fmtCm(usavelC) + '): dividida em ' + baseDiv.pedacos.length + ' peças com emenda sobre divisória.');
      else aviso('Base com ' + fmtCm(L) + ' passam do comprimento da chapa (' + fmtCm(usavelC) + '): o marceneiro precisará de emenda — prefira posicioná-la sobre uma divisória.');
    }

    var hLat = Hc - T;
    // cantos frontais arredondados: uma peça curva (MDF curvado ou maciço) no canto, alinhada com as frentes;
    // a lateral começa atrás dela
    var raioC = cantosArred ? clamp(+spec.cantos.raio || 50, Tf + 10, Math.min(200, Dc / 2)) : 0;
    // a curva só pode entrar na caixa no lugar da lateral (senão invade o vão): limita o raio
    var raioMax = Tf + 10;
    for (var rr = Tf + 10; rr <= 200; rr++) { if (rr - Math.sqrt(rr * rr - (rr - Tf) * (rr - Tf)) <= T) raioMax = rr; else break; }
    if (raioC > raioMax) { info('Canto arredondado de R' + Math.round(raioC / 10) + ' cm não cabe com lateral de ' + T + ' mm: ficou R' + (raioMax / 10).toFixed(1).replace('.', ',') + ' cm. Para raio maior, use lateral dupla (36 mm) ou coluna de canto.'); raioC = raioMax; }
    [0, L - T].forEach(function (x, k) {
      var adj = (k === 0 && vaosM[0].cuba) || (k === 1 && vaosM[nV - 1].cuba);
      var yL = raioC ? raioC - Tf : 0;
      fab.chapa({ nome: k === 0 ? 'Lateral esquerda' : 'Lateral direita', grupo: 'caixa', mat: matExt, eixoEsp: 'x',
        x: x, y: yL, z: z0 + T, dx: T, dy: Dc - yL, dz: hLat, veio: 'z', fitas: ['z'], obs: (adj ? 'Recorte p/ cuba (2 cm de folga)' : '') + (raioC ? (adj ? ' · ' : '') + 'Começa atrás do canto arredondado' : '') });
      if (raioC) {
        var pts = cantoArredondado(raioC, T, Tf, k === 1);
        fab.objeto({ nome: 'Canto arredondado R' + Math.round(raioC / 10) + ' cm', grupo: 'caixa', mat: matExt, x: k === 0 ? 0 : L - raioC, y: -Tf, z: z0 + T, dx: raioC, dy: raioC, dz: hLat,
          forma: { plano: 'xy', pts: pts }, obs: 'MDF curvado (flexível) ou maciço torneado, colado na lateral; a frente começa depois dele' });
        if (estilo === 'ripada') ripasNaCurva(k === 1, z0 + T, hLat);
        if (calcoCanto > 0.5) fab.chapa({ nome: 'Calço da lateral (canto arredondado)', grupo: 'caixa', mat: matInt, eixoEsp: 'x', x: k === 0 ? T : L - T - calcoCanto, y: yL, z: z0 + T, dx: calcoCanto, dy: Math.min(Dc, profUtil) - yL - 5, dz: hLat - T, veio: 'z', fitas: [], obs: 'Afasta corrediças e dobradiças da curva do canto' });
      }
    });
    // frente ripada com canto arredondado: as ripas seguem a curva (qualquer raio), sem o canto liso no meio.
    // Verticais: ripas retas em leque, tangentes ao arco, com o mesmo passo da frente. Horizontais: ripas curvadas.
    function ripasNaCurva(direita, zc, hc) {
      if (ripa.modelo === 'canelado') { if (!cont.avisoCurvaCanelado) { cont.avisoCurvaCanelado = true; info('Canelado é usinado na chapa: no canto arredondado ele não acompanha a curva (fica liso). Para seguir a curva, use ripas sobre a chapa.'); } return; }
      var r = raioC, e = ripa.modelo === 'sobre' ? ripa.espessura : Math.min(ripa.espessura, 20), w = ripa.largura;
      var cx = direita ? L - r : r, cy = r - Tf, a0 = direita ? Math.PI * 1.5 : Math.PI, rm = r + e / 2;
      var obsC = 'acompanha o canto arredondado R' + Math.round(r / 10) + ' cm' + (ripa.perfil !== 'reto' ? ' · perfil ' + RIPA_PERFIS[ripa.perfil] : '');
      function poli(pts, z, dz, nome, obs) {
        var bx = Math.min.apply(null, pts.map(function (q) { return q[0]; })), by = Math.min.apply(null, pts.map(function (q) { return q[1]; }));
        var mx = Math.max.apply(null, pts.map(function (q) { return q[0]; })), my = Math.max.apply(null, pts.map(function (q) { return q[1]; }));
        fab.objeto({ nome: nome, grupo: 'frente', mat: 'frente', x: bx, y: by, z: z, dx: mx - bx, dy: my - by, dz: dz,
          forma: { plano: 'xy', pts: pts.map(function (q) { return [Math.round((q[0] - bx) * 10) / 10, Math.round((q[1] - by) * 10) / 10]; }) }, obs: obs });
      }
      var n = 0;
      if (ripa.direcao === 'horizontal') {
        var passoH = w + ripa.espaco, nH = Math.max(1, Math.floor((hc + ripa.espaco) / passoH)), z0H = zc + (hc - (nH * w + (nH - 1) * ripa.espaco)) / 2;
        var seg = Math.max(8, Math.ceil(r / 10)), arco = [];
        for (var q = 0; q <= seg; q++) { var aq = a0 + (Math.PI / 2) * q / seg; arco.push([Math.cos(aq), Math.sin(aq)]); }
        var banda = arco.map(function (u) { return [cx + u[0] * (r + e), cy + u[1] * (r + e)]; }).concat(arco.slice().reverse().map(function (u) { return [cx + u[0] * r, cy + u[1] * r]; }));
        for (var h = 0; h < nH; h++) { poli(banda, z0H + h * passoH, w, 'Ripa curvada', 'Ripa curvada (MDF flexível ou maciço vergado) · ' + obsC); n++; }
      } else {
        var passo = w + ripa.espaco, arcoL = rm * Math.PI / 2;
        var nV = Math.max(1, Math.floor((arcoL + ripa.espaco) / passo)), s0 = (arcoL - (nV * w + (nV - 1) * ripa.espaco)) / 2;
        for (var i = 0; i < nV; i++) {
          var a = a0 + (s0 + i * passo + w / 2) / rm, ux = Math.cos(a), uy = Math.sin(a), tx = -uy, ty = ux;
          var px = cx + ux * r, py = cy + uy * r;
          poli([[px - tx * w / 2, py - ty * w / 2], [px + tx * w / 2, py + ty * w / 2], [px + tx * w / 2 + ux * e, py + ty * w / 2 + uy * e], [px - tx * w / 2 + ux * e, py - ty * w / 2 + uy * e]],
            zc, hc, 'Ripa da curva', 'Ripa colada no canto, em leque · ' + obsC);
          n++;
        }
      }
      cont.ripas += n;
      cont.ripasCurva = (cont.ripasCurva || 0) + n;
    }
    if (raioC && embutida) info('Cantos arredondados com frentes embutidas: o canto fica na frente da caixa e as frentes começam depois dele.');
    if (hLat > usavelC) aviso('Laterais com ' + fmtCm(hLat) + ' passam do comprimento útil da chapa (' + fmtCm(usavelC) + ').');
    if (Dc > usavelL) aviso('Profundidade de ' + fmtCm(Dc) + ' passa da largura útil da chapa (' + fmtCm(usavelL) + ').');

    var topoDiv = dividirSobreApoios(T, L - T, divs, maxEmenda);
    if (topoTravessas) {
      var tl = Math.min(spec.travessaLargura, Dc / 2);
      topoDiv.pedacos.forEach(function (pc, k) {
        var suf = topoDiv.pedacos.length > 1 ? ' ' + (k + 1) : '';
        var longo = (pc[1] - pc[0]) > usavelC ? 'Peça de chapa emendada' : '';
        fab.chapa({ nome: 'Travessa superior frontal' + suf, grupo: 'caixa', mat: matInt, eixoEsp: 'z',
          x: pc[0], y: 0, z: zTop - T, dx: pc[1] - pc[0], dy: tl, dz: T, veio: 'x', fitas: ['x'], obs: longo });
        fab.chapa({ nome: 'Travessa superior traseira' + suf, grupo: 'caixa', mat: matInt, eixoEsp: 'z',
          x: pc[0], y: Dc - tl, z: zTop - T, dx: pc[1] - pc[0], dy: tl, dz: T, veio: 'x', fitas: [], obs: longo });
      });
      info('Sem chapa de cima: duas travessas (frente e fundo) amarram a caixaria' + (tipo === 'balcao' || tipo === 'gabinete' ? ' e apoiam a pedra.' : '.'));
    } else {
      topoDiv.pedacos.forEach(function (pc, k) {
        fab.chapa({ nome: topoDiv.pedacos.length > 1 ? 'Topo ' + (k + 1) : 'Topo', grupo: 'caixa', mat: (aereoLike || tipo === 'gaveteiro') ? matExt : matInt, eixoEsp: 'z',
          x: pc[0], y: 0, z: zTop - T, dx: pc[1] - pc[0], dy: Dc, dz: T, veio: 'x', fitas: ['x'] });
      });
    }

    divs.forEach(function (xc, k) {
      var adjCuba = vaosM[k].cuba || vaosM[k + 1].cuba;
      fab.chapa({ nome: 'Divisória', grupo: 'caixa', mat: matInt, eixoEsp: 'x',
        x: xc - T / 2, y: 0, z: z0 + T, dx: T, dy: Dc, dz: Hc - 2 * T, veio: 'z', fitas: ['z'],
        obs: adjCuba ? 'Recorte p/ cuba (2 cm de folga)' : '' });
      if (duplaDir[k]) {
        fab.chapa({ nome: 'Divisória (2ª chapa)', grupo: 'caixa', mat: matInt, eixoEsp: 'x',
          x: duplaDir[k] === 1 ? xc + T / 2 : xc - 3 * T / 2, y: 0, z: z0 + T, dx: T, dy: Dc, dz: Hc - 2 * T, veio: 'z', fitas: ['z'],
          obs: 'Divisória dupla: uma chapa para as corrediças, outra para prateleiras e dobradiças' });
        cont.divDuplas = (cont.divDuplas || 0) + 1;
      }
    });
    if (cont.divDuplas) info('Divisória dupla em ' + cont.divDuplas + ' lugar(es), ao lado das gavetas: uma chapa recebe as corrediças e a outra as prateleiras e dobradiças (os parafusos não se encontram).');

    // Fundo (o vão livre das pernas fica sem fundo; leva uma travessa de fundo no alto que trava o móvel)
    function vaoLivre(vm) { return vm.secoes[0] && vm.secoes[0].cfg && vm.secoes[0].cfg.tipo === 'livre'; }
    // módulo da cuba sem fundo: travessa de fundo no alto (estrutura), deixando sifão e registros livres
    vaosM.forEach(function (vm) {
      if (!vm.cuba || (spec.cuba && spec.cuba.fundo === 'furo')) return;
      fab.chapa({ nome: 'Travessa de fundo', grupo: 'caixa', mat: matInt, eixoEsp: 'y', x: vm.il, y: Dc - T, z: zTop - T - 100, dx: vm.largInt, dy: T, dz: 100, veio: 'x', fitas: ['x'], vao: vm.idx, obs: 'Estrutura do módulo da cuba (sem fundo): trava o esquadro' });
    });
    vaosM.forEach(function (vm) {
      if (!vaoLivre(vm)) return;
      var hT2 = Math.min(250, Math.max(120, (zTop - z0) * 0.3));
      fab.chapa({ nome: 'Travessa de fundo', grupo: 'caixa', mat: matInt, eixoEsp: 'y', x: vm.il, y: Dc - T, z: zTop - T - hT2, dx: vm.largInt, dy: T, dz: hT2, veio: 'x', fitas: ['x'], vao: vm.idx, obs: 'Trava o móvel no vão das pernas' });
    });
    // módulo da cuba: sem fundo (padrão) ou com fundo e furo para o sifão / esgoto
    var cubaFundo = spec.cuba && spec.cuba.fundo === 'furo';
    function furoSifao(px, pz, pdx, pdz) {
      var d = clamp(+spec.cuba.furo || 100, 40, 200);
      var zf = (+spec.cuba.alturaFuro || 500) - (spec.base && spec.base.tipo === 'suspenso' ? (+spec.elevacao || 0) : 0);
      var cx = clamp(+spec.cuba.centro - px, d / 2 + 10, pdx - d / 2 - 10), cz = clamp(zf - pz, d / 2 + 10, pdz - d / 2 - 10);
      return { x: r1(cx), z: r1(cz), d: d };
    }
    if (fundoTipo !== 'nenhum' && cubaFundo) {
      vaosM.forEach(function (vm) {
        if (!vm.cuba) return;
        var px = fundoTipo === 'sobreposto' ? vm.il : vm.il - spec.fundo.rasgo, pdx = fundoTipo === 'sobreposto' ? vm.largInt : vm.largInt + 2 * spec.fundo.rasgo;
        var zb2 = fundoTipo === 'sobreposto' ? z0 + T : z0 + T - spec.fundo.rasgo, zt2 = fundoTipo === 'sobreposto' ? zTop - T : (topoTravessas ? zTop : zTop - T + spec.fundo.rasgo);
        var yF2 = fundoTipo === 'sobreposto' ? Dc - F : D - spec.fundo.recuoEncaixe - F;
        // o furo vai só no vão onde está o eixo da cuba; os outros vãos sob a cuba ganham fundo liso removível
        var temFuro = +spec.cuba.centro >= vm.il && +spec.cuba.centro <= vm.ir;
        var fu = temFuro ? furoSifao(px, zb2, pdx, zt2 - zb2) : null;
        var pf2 = fab.chapa({ nome: 'Fundo da cuba', grupo: 'fundo', mat: 'fundo', eixoEsp: 'y', x: px, y: yF2, z: zb2, dx: pdx, dy: F, dz: zt2 - zb2, fitas: [], vao: vm.idx,
          obs: 'Removível (parafusos)' + (fu ? ' · furo Ø' + fu.d + ' mm p/ sifão a ' + Math.round(fu.z + zb2) + ' mm da base' : '') });
        if (pf2 && fu) pf2.furo = fu;
      });
    }
    if (fundoTipo !== 'nenhum') {
      if (fundoTipo === 'sobreposto') {
        var runs = [], atual = null;
        var maxRun = Hc > usavelL ? usavelL : usavelC;
        vaosM.forEach(function (vm) {
          if (vm.cuba || vaoLivre(vm)) { atual = null; return; }
          var a = vm.idx === 0 ? 0 : vm.x0, b = vm.idx === nV - 1 ? L : vm.x1;
          if (atual && (b - atual[0]) <= maxRun && Math.abs(atual[1] - a) < 0.01) atual[1] = b;
          else { atual = [a, b]; runs.push(atual); }
        });
        runs.forEach(function (rn) {
          fab.chapa({ nome: 'Fundo', grupo: 'fundo', mat: 'fundo', eixoEsp: 'y',
            x: rn[0], y: Dc, z: z0, dx: rn[1] - rn[0], dy: F, dz: Hc, fitas: [], obs: 'Pregado/grampeado atrás' });
        });
      } else {
        var rasgo = spec.fundo.rasgo;
        vaosM.forEach(function (vm) {
          if (vm.cuba || vaoLivre(vm)) return;
          var zb = z0 + T - rasgo, zt = topoTravessas ? zTop : zTop - T + rasgo;
          fab.chapa({ nome: 'Fundo', grupo: 'fundo', mat: 'fundo', eixoEsp: 'y',
            x: vm.il - rasgo, y: D - spec.fundo.recuoEncaixe - F, z: zb, dx: vm.largInt + 2 * rasgo, dy: F, dz: zt - zb,
            fitas: [], vao: vm.idx, obs: 'Encaixado em rasgo de ' + rasgo + ' mm' });
        });
      }
    }
    if (cubaAtiva && vaosM.some(function (v) { return v.cuba; })) {
      info('Cuba detectada' + (spec.cuba.origem === 'modelo' ? ' no modelo' : '') + ': o módulo da pia fica ' + (spec.cuba.fundo === 'furo' ? 'com fundo removível furado para o sifão' : 'sem fundo') + ', sem prateleira na altura do sifão e laterais, divisórias, travessas e gavetas recortadas com 2 cm de folga.');
    }

    // ================================================================
    // INTERIOR + FRENTES
    // ================================================================
    var maxVaoPrat = 0, vaosLargosPrat = [];
    var seqGav = 0;
    // com puxador cava em balcão, a travessa da cava ocupa os 76 mm de cima atrás das frentes
    var temTravCava = pux.tipo === 'cava' && (tipo === 'balcao' || tipo === 'gabinete') && topoTravessas;
    var topoTravCava = zTop - T - 76;
    var puxPos = pux.posicao === 'auto' ? (aereoLike ? 'base' : (tipo === 'balcao' || tipo === 'gabinete' || tipo === 'gaveteiro' ? 'topo' : 'lateral')) : pux.posicao;

    function puxadorConta() { if (pux.tipo !== 'toque' && pux.tipo !== 'nenhum') cont.puxadores++; }

    // Puxador / cava em uma frente (px..px+pw, pz..pz+ph)
    // centro do puxador vertical medido do piso: o escolhido ou, em porta alta, 110 cm (altura da mão)
    function centroPuxadorPiso(z, h) {
      var elev = spec.base && spec.base.tipo === 'suspenso' ? (+spec.elevacao || 0) : 0;
      var c = isNum(+pux.alturaPiso) && +pux.alturaPiso > 0 ? +pux.alturaPiso - elev : (h > 1500 ? 1100 - elev : null);
      return c !== null && c > z + 100 && c < z + h - 100 ? c : null; // só se a porta passa por essa altura
    }
    function aplicarPuxador(frenteP, info2) {
      // info2: {x, z, w, h, y0, conj, tipoFrente:'porta'|'gaveta'|'basculante', lado:'esq'|'dir'|'topo', vao, col, secao}
      var w = info2.w, h = info2.h, x = info2.x, z = info2.z, y0 = info2.y0 - (info2.vidro ? 0 : yApar);
      var refs = { vao: info2.vao, col: info2.col, secao: info2.secao, conj: info2.conj };
      // basculante abre para cima (dobradiças no alto): o puxador vai na borda de baixo, salvo pedido
      var posV = info2.tipoFrente === 'gaveta' ? (puxPos === 'base' ? 'base' : 'topo') : info2.tipoFrente === 'basculante' ? (pux.posicao === 'topo' ? 'topo' : 'base') : puxPos;
      if (pux.tipo === 'passante') return; // a própria porta passa da caixa
      if (pux.tipo === 'cava' && (estilo === 'ripada' || estilo === 'palhinha')) return; // abre por toque nessas frentes
      if (pux.tipo === 'cava' && frenteP) {
        // chanfro 45° na borda superior (ou inferior) traseira da frente
        var c = clamp(pux.tamanho, 8, Tf - 4);
        var yF = 0, yB = Tf; // local ao perfil (y para trás)
        var pts;
        if (posV === 'base') pts = [[yF, 0], [yB - c, 0], [yB, c], [yB, h], [yF, h]];
        else pts = [[yF, 0], [yB, 0], [yB, h - c], [yB - c, h], [yF, h]];
        if (posV === 'lateral') pts = [[yF, 0], [yB, 0], [yB, h - c], [yB - c, h], [yF, h]];
        if (pux.cavaTipo === 'reta') {
          // rasgo reto na frente (12 mm de altura), deixando 6 mm atrás: os dedos entram por cima/por baixo
          var hc = 12, lip = 6;
          pts = posV === 'base' ? [[0, hc], [yB - lip, hc], [yB - lip, 0], [yB, 0], [yB, h], [0, h]] : [[0, 0], [yB, 0], [yB, h], [yB - lip, h], [yB - lip, h - hc], [0, h - hc]];
        }
        if (pux.cavaTipo === 'u') {
          // rasgo em U por trás: lábio da frente inteiro, canal de 8 mm para os dedos, parte de trás mais baixa
          var lab = 6, can = 8, fund = 16;
          pts = posV === 'base'
            ? [[0, 0], [lab, 0], [lab, fund], [lab + can, fund], [lab + can, 4], [yB, 4], [yB, h], [0, h]]
            : [[0, 0], [yB, 0], [yB, h - 4], [lab + can, h - 4], [lab + can, h - fund], [lab, h - fund], [lab, h], [0, h]];
        }
        frenteP.forma = { plano: 'yz', pts: pts, cava: posV };
        return;
      }
      if (pux.tipo === 'recorte' && frenteP) {
        // recorte usinado na frente (puxador invisível): atravessa a chapa; na porta fica na borda de abertura
        var tipoR = RECORTES[pux.recorte] ? pux.recorte : 'oval';
        var ehPorta = info2.tipoFrente === 'porta';
        var abre = ehPorta ? (info2.lado === 'esq' ? 'dir' : 'esq') : (posV === 'base' ? 'base' : 'topo');
        var zcR = ehPorta ? (function () {
          var cP = centroPuxadorPiso(z, h);
          if (cP !== null) return cP - z;
          return tipo === 'aereo' || posV === 'base' ? Math.min(140, h / 2) : (tipo === 'balcao' ? h - Math.min(140, h / 2) : h / 2);
        })() : (abre === 'base' ? 40 : h - 40);
        var xcR = ehPorta ? (abre === 'dir' ? w - 40 : 40) : w / 2;
        if (tipoR === 'oval' || tipoR === 'quadrado' || tipoR === 'triangulo') { if (!ehPorta) zcR = abre === 'base' ? 0 : h; }
        var polR = poligonoRecorte(tipoR, w, h, { abre: abre, zc: zcR, xc: xcR, cantoBase: z > z0 + 80 ? true : (z + h < zTop - 80 ? false : (tipo === 'aereo' || posV === 'base')) });
        frenteP.recortes = (frenteP.recortes || []).concat([{ tipo: tipoR, pts: polR.map(function (q) { return [r1(q[0]), r1(q[1])]; }) }]);
        frenteP.obs = (frenteP.obs ? frenteP.obs + ' · ' : '') + 'puxador usinado: ' + RECORTES[tipoR].toLowerCase() + ' (CNC, atravessa a chapa; borda do recorte com fita ou pintura)';
        cont.recortes = (cont.recortes || 0) + 1;
        return;
      }
      if (pux.tipo === 'botao') {
        var bxB = info2.tipoFrente === 'porta' ? (info2.lado === 'esq' ? x + w - 55 : x + 25) : x + w / 2 - 15;
        var bzB = info2.tipoFrente === 'porta' ? (tipo === 'aereo' || posV === 'base' ? z + 50 : (tipo === 'balcao' ? z + h - 80 : z + h / 2 - 15)) : (posV === 'base' ? z + 30 : z + h - 60);
        fab.objeto({ nome: 'Puxador botão', grupo: 'ferragem', mat: 'metal', x: bxB, y: y0 - 25, z: bzB, dx: 30, dy: 25, dz: 30, vao: refs.vao, col: refs.col, secao: refs.secao, conj: refs.conj });
        cont.botoes++;
        return;
      }
      if (pux.tipo === 'testeira') {
        fab.objeto({ nome: 'Perfil testeira 45°', grupo: 'ferragem', mat: 'metal', x: x, y: y0 - 18, z: posV === 'base' ? z : z + h - 18, dx: w, dy: 18, dz: 18, vao: refs.vao, col: refs.col, secao: refs.secao, conj: refs.conj, forma: { plano: 'yz', pts: posV === 'base' ? [[0, 18], [18, 18], [18, 0]] : [[0, 0], [18, 0], [18, 18]] } });
        cont.puxadorPerfilMm += w;
        return;
      }
      if (pux.tipo === 'meu') {
        // puxador da biblioteca: comprimento real (ou esticado, se for perfil), saindo da frente
        var md = pux.bib.medidas.map(Number), est = pux.bib.encaixe === 'esticar';
        var vertP = info2.tipoFrente === 'porta' && posV === 'lateral';
        var dispP = vertP ? h - 80 : w - 60;
        var longo = Math.max(10, Math.min(dispP, est ? (+pux.comprimento || md[0]) : md[0]));
        var proj = pux.bib.deitar ? md[2] : md[1], altP = pux.bib.deitar ? md[1] : md[2];
        var mx, mz, mw, mh;
        if (vertP) {
          mw = altP; mh = longo;
          mx = info2.lado === 'esq' ? x + w - 33 - altP : x + 33;
          mz = z + (tipo === 'balcao' ? h - longo - 60 : (tipo === 'aereo' ? 60 : (h - longo) / 2));
          var cPisoM = centroPuxadorPiso(z, h);
          if (cPisoM !== null) mz = clamp(cPisoM - longo / 2, z + 40, z + h - longo - 40);
        } else {
          mw = longo; mh = altP;
          mx = x + (w - longo) / 2;
          mz = posV === 'base' ? z + 35 : z + h - 35 - altP;
        }
        fab.objeto({ nome: 'Puxador ' + pux.bib.nome, grupo: 'ferragem', mat: 'metal', x: mx, y: y0 - proj, z: mz, dx: mw, dy: proj, dz: mh,
          vao: refs.vao, col: refs.col, secao: refs.secao, conj: refs.conj, biblio: bibDe(pux.bib, { longo: vertP ? 'z' : 'x' }) });
        return;
      }
      if (pux.tipo === 'alca' || pux.tipo === 'barra') {
        var compMax = pux.tipo === 'barra' ? 800 : pux.comprimento;
        var comp = Math.min(compMax, (info2.tipoFrente === 'porta' && posV === 'lateral') ? h - 80 : w - 60);
        var bx, bz, bw, bh;
        if (info2.tipoFrente === 'porta' && posV === 'lateral') {
          bw = 12; bh = comp;
          bx = info2.lado === 'esq' ? x + w - 45 : x + 33;
          bz = z + (tipo === 'balcao' ? h - comp - 60 : (tipo === 'aereo' ? 60 : (h - comp) / 2));
          var cPiso = centroPuxadorPiso(z, h);
          if (cPiso !== null) bz = clamp(cPiso - comp / 2, z + 40, z + h - comp - 40);
        } else {
          bw = comp; bh = 12;
          bx = x + (w - comp) / 2;
          bz = posV === 'base' ? z + 35 : z + h - 47;
        }
        fab.objeto({ nome: pux.tipo === 'barra' ? 'Puxador barra' : 'Puxador alça', grupo: 'ferragem', mat: 'metal', x: bx, y: y0 - 28, z: bz, dx: bw, dy: 28, dz: bh,
          vao: refs.vao, col: refs.col, secao: refs.secao, conj: refs.conj });
        return;
      }
      if (pux.tipo === 'perfil') {
        var ph = 22;
        var pzp = posV === 'base' ? z : z + h - ph;
        // frente lisa/moldura: o perfil entra NO LUGAR da borda da frente (a chapa fica 22 mm menor), alinhado
        // com a face dela; é assim que o perfil de alumínio é parafusado na marcenaria. Sem nada sobrando para fora.
        var embutePerfil = frenteP && frenteP.cortavel && frenteP.mat === 'frente' && (estilo === 'lisa' || estilo === 'moldura');
        if (embutePerfil) {
          var vertical = info2.tipoFrente === 'porta' && posV === 'lateral';
          var redu = vertical ? 20 : ph;
          var eixoR = vertical ? 'dx' : 'dz';
          var antes = frenteP[eixoR];
          if (antes - redu > 60) {
            frenteP[eixoR] = r1(antes - redu);
            if (vertical && info2.lado !== 'esq') frenteP.x = r1(frenteP.x + redu);
            if (!vertical && posV === 'base') frenteP.z = r1(frenteP.z + redu);
            if (frenteP.corte) { if (frenteP.corte.c === antes) frenteP.corte.c = frenteP[eixoR]; else if (frenteP.corte.l === antes) frenteP.corte.l = frenteP[eixoR]; }
            frenteP.obs = (frenteP.obs ? frenteP.obs + ' · ' : '') + 'descontado ' + redu + ' mm do perfil puxador';
            var yF = frenteP.y, dyF = frenteP.dy;
            if (vertical) {
              fab.objeto({ nome: 'Perfil puxador', grupo: 'ferragem', mat: 'metal', x: info2.lado === 'esq' ? x + w - redu : x, y: yF, z: z, dx: redu, dy: dyF, dz: h, vao: refs.vao, col: refs.col, secao: refs.secao, conj: refs.conj,
                forma: { plano: 'xz', pts: info2.lado === 'esq' ? [[0, 0], [redu, 0], [redu, h], [0, h]] : [[0, 0], [redu, 0], [redu, h], [0, h]] } });
              cont.puxadorPerfilMm += h;
            } else {
              // seção em "J": aba na face da frente e o vão para os dedos atrás
              var pts = posV === 'base' ? [[0, 0], [dyF, 0], [dyF, 2], [4, 2], [4, ph], [0, ph]] : [[0, 0], [4, 0], [4, ph - 2], [dyF, ph - 2], [dyF, ph], [0, ph]];
              fab.objeto({ nome: 'Perfil puxador', grupo: 'ferragem', mat: 'metal', x: x, y: yF, z: posV === 'base' ? z : z + h - ph, dx: w, dy: dyF, dz: ph, vao: refs.vao, col: refs.col, secao: refs.secao, conj: refs.conj,
                forma: { plano: 'yz', pts: pts } });
              cont.puxadorPerfilMm += w;
            }
            return;
          }
        }
        if (info2.tipoFrente === 'porta' && posV === 'lateral') {
          var pxp = info2.lado === 'esq' ? x + w - 20 : x;
          fab.objeto({ nome: 'Perfil puxador', grupo: 'ferragem', mat: 'metal', x: pxp, y: y0 - 16, z: z + 40, dx: 20, dy: 16, dz: h - 80, vao: refs.vao, col: refs.col, secao: refs.secao, conj: refs.conj });
          cont.puxadorPerfilMm += h - 80;
        } else {
          fab.objeto({ nome: 'Perfil puxador', grupo: 'ferragem', mat: 'metal', x: x, y: y0 - 16, z: pzp, dx: w, dy: 16, dz: ph, vao: refs.vao, col: refs.col, secao: refs.secao, conj: refs.conj });
          cont.puxadorPerfilMm += w;
        }
      }
    }

    // Frente com estilo: lisa, ripada (ripas aplicadas), moldura (quadro aplicado) ou vidro canelado (quadro de alumínio)
    function frente(o) {
      var rf = { vao: o.vao, col: o.col, secao: o.secao, conj: o.conj };
      function comRef(obj) { obj.vao = rf.vao; obj.col = rf.col; obj.secao = rf.secao; obj.conj = rf.conj; return obj; }
      if (estilo === 'vidro' && o.vidroOk && (fr.vidroForma === 'arco' || fr.vidroForma === 'oval') && o.w >= 200 && o.h >= 300) {
        // folha de MDF com o vão em arco (ou oval) recortado na CNC e o vidro colado por trás num rebaixo
        var mA = 60, wv = o.w - 2 * mA, hv = o.h - 2 * mA, rA2 = wv / 2, ptsA = [];
        var oval = fr.vidroForma === 'oval';
        ptsA.push([mA, mA + (oval ? rA2 : 0)]);
        if (oval) for (var qa = 0; qa <= 12; qa++) { var aa = Math.PI + Math.PI * qa / 12; ptsA.push([mA + rA2 + Math.cos(aa) * rA2, mA + rA2 + Math.sin(aa) * rA2]); }
        else ptsA.push([mA + wv, mA]);
        for (var qb = 0; qb <= 12; qb++) { var ab = Math.PI * qb / 12; ptsA.push([mA + rA2 + Math.cos(ab) * rA2, mA + hv - rA2 + Math.sin(ab) * rA2]); }
        ptsA = ptsA.map(function (p) { return [r1(p[0]), r1(p[1])]; });
        var bA = fab.chapa(comRef({ nome: o.nome, grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x, y: o.y0, z: o.z, dx: o.w, dy: Tf, dz: o.h, veio: o.veio, fitas: ['x', 'x', 'z', 'z'], meta: o.meta,
          obs: (o.obs ? o.obs + ' · ' : '') + 'vão em ' + (oval ? 'oval' : 'arco') + ' recortado (CNC), rebaixo 6 mm atrás para o vidro' }));
        if (bA) bA.recortes = [{ tipo: 'vidro', pts: ptsA }];
        fab.objeto(comRef({ nome: VIDROS[vidroTipo].nome + ' (vão em arco)', grupo: 'frente', mat: 'vidro', x: o.x + mA - 8, y: o.y0 + Tf - 6, z: o.z + mA - 8, dx: wv + 16, dy: 4, dz: hv + 16, obs: 'colado no rebaixo atrás da folha' }));
        cont.vidroM2 += (wv + 16) * (hv + 16) / 1e6;
        return bA;
      }
      if (estilo === 'vidro' && o.vidroOk) {
        var pf = 20;
        fab.objeto(comRef({ nome: 'Perfil alumínio da porta', grupo: 'frente', mat: 'metal', x: o.x, y: o.y0, z: o.z, dx: pf, dy: Tf, dz: o.h }));
        fab.objeto(comRef({ nome: 'Perfil alumínio da porta', grupo: 'frente', mat: 'metal', x: o.x + o.w - pf, y: o.y0, z: o.z, dx: pf, dy: Tf, dz: o.h }));
        fab.objeto(comRef({ nome: 'Perfil alumínio da porta', grupo: 'frente', mat: 'metal', x: o.x + pf, y: o.y0, z: o.z, dx: o.w - 2 * pf, dy: Tf, dz: pf }));
        fab.objeto(comRef({ nome: 'Perfil alumínio da porta', grupo: 'frente', mat: 'metal', x: o.x + pf, y: o.y0, z: o.z + o.h - pf, dx: o.w - 2 * pf, dy: Tf, dz: pf }));
        fab.objeto(comRef({ nome: VIDROS[vidroTipo].nome, grupo: 'frente', mat: 'vidro', x: o.x + pf, y: o.y0 + Tf / 2 - 2, z: o.z + pf, dx: o.w - 2 * pf, dy: 4, dz: o.h - 2 * pf, meta: o.meta, obs: o.obs }));
        cont.vidroM2 += (o.w - 2 * pf) * (o.h - 2 * pf) / 1e6; cont.perfilVidroMm += 2 * (o.w + o.h);
        return null;
      }
      if (estilo === 'palhinha' && o.vidroOk && o.w >= 240 && o.h >= 240) {
        // quadro de MDF (montantes de 70 mm, largos para o caneco da dobradiça) com a tela presa num rebaixo
        var qm = 70, ytela = o.y0 + Tf / 2 - 1.5;
        var mE = fab.chapa(comRef({ nome: o.nome + ' · montante', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x, y: o.y0, z: o.z, dx: qm, dy: Tf, dz: o.h, veio: 'z', fitas: ['z', 'z', 'x', 'x'], obs: 'quadro p/ tela · rebaixo 8 × 6 mm', meta: o.meta }));
        fab.chapa(comRef({ nome: o.nome + ' · montante', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x + o.w - qm, y: o.y0, z: o.z, dx: qm, dy: Tf, dz: o.h, veio: 'z', fitas: ['z', 'z', 'x', 'x'], obs: 'quadro p/ tela · rebaixo 8 × 6 mm' }));
        fab.chapa(comRef({ nome: o.nome + ' · travessa', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x + qm, y: o.y0, z: o.z, dx: o.w - 2 * qm, dy: Tf, dz: qm, veio: 'x', fitas: ['x'], obs: 'quadro p/ tela · cavilha/cola' }));
        fab.chapa(comRef({ nome: o.nome + ' · travessa', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x + qm, y: o.y0, z: o.z + o.h - qm, dx: o.w - 2 * qm, dy: Tf, dz: qm, veio: 'x', fitas: ['x'], obs: 'quadro p/ tela · cavilha/cola' }));
        fab.objeto(comRef({ nome: 'Tela ' + telaInfo.nome.toLowerCase(), grupo: 'frente', mat: 'tela', x: o.x + qm, y: ytela, z: o.z + qm, dx: o.w - 2 * qm, dy: 3, dz: o.h - 2 * qm, obs: o.obs }));
        cont.telaM2 = (cont.telaM2 || 0) + (o.w - 2 * qm + 16) * (o.h - 2 * qm + 16) / 1e6;
        return mE;
      }
      if (estilo === 'ripada' && ripa.modelo === 'muxarabi' && ripa.muxarabi === 'furado' && o.vidroOk && o.w >= 200 && o.h >= 200) {
        // muxarabi em chapa furada (CNC): furos quadrados ou redondos em grade, margem de 70 mm para a dobradiça
        var mg = 70, tamF = clamp(ripa.espaco, 8, 120), barra = Math.max(4, ripa.largura), passoF = tamF + barra;
        var nxF = Math.max(1, Math.floor((o.w - 2 * mg + barra) / passoF)), nzF = Math.max(1, Math.floor((o.h - 2 * mg + barra) / passoF));
        var x0F = (o.w - (nxF * passoF - barra)) / 2, z0F = (o.h - (nzF * passoF - barra)) / 2;
        var redondo = ripa.furo === 'redondo', oblongo = ripa.furo === 'oblongo';
        var tamW = tamF;
        if (oblongo) { tamW = Math.max(tamF * 2, o.w - 2 * mg); nxF = 1; x0F = (o.w - tamW) / 2; }
        var cF = fab.chapa(comRef({ nome: o.nome, grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x, y: o.y0, z: o.z, dx: o.w, dy: Tf, dz: o.h, veio: o.veio, fitas: ['x', 'x', 'z', 'z'], meta: o.meta,
          obs: (o.obs ? o.obs + ' · ' : '') + 'muxarabi CNC: ' + (nxF * nzF) + (oblongo ? ' rasgos oblongos ' + Math.round(tamW) + ' × ' + tamF : ' furos ' + (redondo ? 'Ø' : '') + tamF + (redondo ? '' : ' × ' + tamF)) + ' mm, passo ' + passoF + ' mm' }));
        if (cF) cF.furos = { formato: oblongo ? 'oblongo' : (redondo ? 'redondo' : 'quadrado'), tamW: r1(tamW), tam: tamF, passo: passoF, x0: r1(x0F), z0: r1(z0F), nx: nxF, nz: nzF, raio: redondo ? 0 : 3 };
        if (cF) cF.obs += ' · dentro dos furos fica o MDF cru (não dá para revestir)' + (redondo ? '' : ' · cantos com o raio da fresa (3 mm)');
        if (!cont.avisoFuroCru) { cont.avisoFuroCru = true; info('Chapa furada: a usinagem é numa placa só (15, 18 ou 25 mm) e dentro dos furos fica o MDF cru, sem revestimento. Para não aparecer, use MDF tingido na massa ou pinte os vãos.'); }
        cont.furosMux = (cont.furosMux || 0) + nxF * nzF;
        if (nxF * nzF > 120 && !cont.avisoFurosMuitos) { cont.avisoFurosMuitos = true; info('Muxarabi com ' + (nxF * nzF) + ' furos por porta: no SketchUp a porta sai lisa (desenhar tantos furos trava o programa); os furos seguem na prancha e na lista para a CNC. Aumente o furo ou o espaço para ver no modelo.'); }
        return cF;
      }
      if (estilo === 'ripada' && (ripa.modelo === 'vazado' || ripa.modelo === 'muxarabi' || ripa.modelo === 'veneziana') && o.vidroOk && o.w >= 200 && o.h >= 200) {
        // quadro (montantes largos o bastante para o caneco da dobradiça) com as ripas encaixadas dentro
        var qmR = Math.max(70, Math.min(90, ripa.largura)), qtR = 60; // 70 mm: cabe o caneco de 35 mm da dobradiça
        var obsP = ripa.perfil !== 'reto' ? ' · perfil ' + RIPA_PERFIS[ripa.perfil] : '';
        var mR = fab.chapa(comRef({ nome: o.nome + ' · montante', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x, y: o.y0, z: o.z, dx: qmR, dy: Tf, dz: o.h, veio: 'z', fitas: ['z', 'z', 'x', 'x'], obs: 'quadro do ' + (ripa.modelo === 'muxarabi' ? 'muxarabi' : 'ripado vazado') + ' · cavilha/cola', meta: o.meta }));
        fab.chapa(comRef({ nome: o.nome + ' · montante', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x + o.w - qmR, y: o.y0, z: o.z, dx: qmR, dy: Tf, dz: o.h, veio: 'z', fitas: ['z', 'z', 'x', 'x'], obs: 'quadro · cavilha/cola' }));
        fab.chapa(comRef({ nome: o.nome + ' · travessa', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x + qmR, y: o.y0, z: o.z, dx: o.w - 2 * qmR, dy: Tf, dz: qtR, veio: 'x', fitas: ['x'], obs: 'quadro · cavilha/cola' }));
        fab.chapa(comRef({ nome: o.nome + ' · travessa', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x + qmR, y: o.y0, z: o.z + o.h - qtR, dx: o.w - 2 * qmR, dy: Tf, dz: qtR, veio: 'x', fitas: ['x'], obs: 'quadro · cavilha/cola' }));
        var xi = o.x + qmR, wi = o.w - 2 * qmR, zi = o.z + qtR, hi = o.h - 2 * qtR;
        var posicoes = function (comp, larg, esp) {
          larg = larg || ripa.largura; esp = esp || ripa.espaco;
          var passoR = larg + esp, n = Math.max(1, Math.floor((comp - esp) / passoR));
          var folgaR = (comp - n * larg) / (n + 1); // vãos iguais, inclusive junto ao quadro
          var out = []; for (var q = 0; q < n; q++) out.push(folgaR + q * (larg + folgaR)); return out;
        };
        var espR = Math.min(ripa.espessura, Tf), nRip = 0;
        if (ripa.modelo === 'muxarabi' && ripa.muxarabi === 'sobreposto') {
          // duas camadas, uma sobre a outra: a escolhida na frente (nas referências, as horizontais), a outra atrás
          var cam = camadaMux(), tot = 2 * cam;
          var yFr = tot <= Tf ? o.y0 : o.y0 - (tot - Tf), yTr = yFr + cam;
          var hFrente = ripa.frenteMux !== 'vertical';
          var yV = hFrente ? yTr : yFr, yH = hFrente ? yFr : yTr;
          posicoes(wi).forEach(function (px) { fab.chapa(comRef({ nome: 'Ripa', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: xi + px, y: yV, z: zi, dx: ripa.largura, dy: cam, dz: hi, veio: 'z', fitas: ['z', 'z'], obs: 'muxarabi sobreposto · camada ' + (hFrente ? 'de trás' : 'da frente') + ' (vertical)' + obsP })); nRip++; });
          posicoes(hi, lH, eH).forEach(function (pz) { fab.chapa(comRef({ nome: 'Ripa', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: xi, y: yH, z: zi + pz, dx: wi, dy: cam, dz: lH, veio: 'x', fitas: ['x', 'x'], obs: 'muxarabi sobreposto · camada ' + (hFrente ? 'da frente' : 'de trás') + ' (horizontal)' + obsP })); nRip++; });
          if (tot > Tf && !cont.avisoMuxSaliente) { cont.avisoMuxSaliente = true; info('Muxarabi sobreposto: as duas camadas somam ' + tot + ' mm e passam da espessura da porta (' + Tf + ' mm); a camada da frente fica ' + (tot - Tf) + ' mm saliente.'); }
        } else if (ripa.modelo === 'muxarabi') {
          // as ripas se cruzam no mesmo plano, com entalhe de meia-madeira (metade da espessura em cada uma)
          posicoes(wi).forEach(function (px) { fab.chapa(comRef({ nome: 'Ripa', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: xi + px, y: o.y0, z: zi, dx: ripa.largura, dy: espR, dz: hi, veio: 'z', fitas: [], obs: 'muxarabi · ripa vertical, encaixe meia-madeira' + obsP })); nRip++; });
          posicoes(hi, lH, eH).forEach(function (pz) { fab.chapa(comRef({ nome: 'Ripa', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: xi, y: o.y0, z: zi + pz, dx: wi, dy: espR, dz: lH, veio: 'x', fitas: [], obs: 'muxarabi · ripa horizontal, encaixe meia-madeira' + obsP })); nRip++; });
        } else if (ripa.modelo === 'veneziana') {
          // lamelas inclinadas 45°: ventila sem deixar ver o interior
          var lamH = Math.max(30, ripa.largura), passoV = lamH * 0.75, nV = Math.max(2, Math.floor((hi - lamH) / passoV) + 1), eL = 8;
          for (var lv = 0; lv < nV; lv++) {
            var zl = zi + lv * passoV;
            fab.chapa(comRef({ nome: 'Lamela da veneziana', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: xi, y: o.y0, z: zl, dx: wi, dy: Tf, dz: Math.min(lamH, zi + hi - zl), veio: 'x', fitas: [],
              forma: { plano: 'yz', pts: [[0, 0], [eL, 0], [Tf, Math.min(lamH, zi + hi - zl) - eL], [Tf, Math.min(lamH, zi + hi - zl)], [Tf - eL, Math.min(lamH, zi + hi - zl)], [0, eL]] }, obs: 'veneziana · lamela 45°, encaixe nos montantes' }));
            nRip++;
          }
        } else if (ripa.direcao === 'horizontal') {
          posicoes(hi).forEach(function (pz) { fab.chapa(comRef({ nome: 'Ripa', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: xi, y: o.y0, z: zi + pz, dx: wi, dy: espR, dz: ripa.largura, veio: 'x', fitas: ['x', 'x'], obs: 'ripado vazado · cavilha nos montantes' + obsP })); nRip++; });
        } else {
          posicoes(wi).forEach(function (px) { fab.chapa(comRef({ nome: 'Ripa', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: xi + px, y: o.y0, z: zi, dx: ripa.largura, dy: espR, dz: hi, veio: 'z', fitas: ['z', 'z'], obs: 'ripado vazado · cavilha nas travessas' + obsP })); nRip++; });
        }
        cont.ripas += nRip; cont.ripasQuadro = (cont.ripasQuadro || 0) + nRip;
        return mR;
      }
      if (estilo === 'palhinha' && o.vidroOk && !cont.avisoTelaPequena) { cont.avisoTelaPequena = true; info('Portas com menos de 24 cm ficam lisas: o quadro de 70 mm de cada lado não deixa espaço para a tela.'); }
      var b = fab.chapa(comRef({ nome: o.nome, grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x, y: o.y0, z: o.z, dx: o.w, dy: Tf, dz: o.h, veio: o.veio, fitas: ['x', 'x', 'z', 'z'], obs: o.obs, meta: o.meta }));
      if (estilo === 'ripada' && ripa.modelo === 'canelado') {
        // usinagem na própria chapa: o relevo vai como uma peça só (não entra no plano de corte)
        var nomeC = CANELADOS[ripa.canelado] ? ripa.canelado : 'roma', horizC = ripa.direcao === 'horizontal';
        var prf = perfilCanelado(nomeC, horizC ? o.h : o.w);
        var passoC = { roma: 12, grappa: 24, milano: 18.7, asolo: 10, venezia: 8.4, firenze: 25 }[nomeC];
        var ptsC = prf.map(function (q) { return [q[0], -q[1]]; }).concat([[horizC ? o.h : o.w, 0], [0, 0]]);
        if (horizC) fab.objeto(comRef({ nome: 'Usinagem canelada', grupo: 'frente', mat: matFrenteAtual, x: o.x, y: o.y0 - 4.8, z: o.z, dx: o.w, dy: 4.8, dz: o.h, forma: { plano: 'yz', pts: ptsC.map(function (q) { return [q[1] + 4.8, q[0]]; }) }, obs: 'canelado ' + CANELADOS[nomeC].nome + ' (horizontal)', canelado: { nome: nomeC, passo: passoC, horiz: true } }));
        else fab.objeto(comRef({ nome: 'Usinagem canelada', grupo: 'frente', mat: matFrenteAtual, x: o.x, y: o.y0 - 4.8, z: o.z, dx: o.w, dy: 4.8, dz: o.h, forma: { plano: 'xy', pts: ptsC.map(function (q) { return [q[0], q[1] + 4.8]; }) }, obs: 'canelado ' + CANELADOS[nomeC].nome, canelado: { nome: nomeC, passo: passoC, horiz: false } }));
        if (b) b.obs = (b.obs ? b.obs + ' · ' : '') + 'painel canelado ' + CANELADOS[nomeC].nome + ' (' + CANELADOS[nomeC].desc + ') usinado na CNC' + (horizC ? ', frisos na horizontal' : '');
        cont.canelado = (cont.canelado || 0) + 1;
      } else if (estilo === 'ripada') {
        // sobre a chapa (também nas gavetas e nas frentes pequenas do vazado/muxarabi)
        var passo = ripa.largura + ripa.espaco, horiz = ripa.direcao === 'horizontal';
        var compR = horiz ? o.h : o.w;
        var nR = Math.max(1, Math.floor((compR + ripa.espaco) / passo));
        var usado = nR * ripa.largura + (nR - 1) * ripa.espaco;
        var r0 = (compR - usado) / 2, obsS = 'Ripa colada na frente' + (ripa.perfil !== 'reto' ? ' · perfil ' + RIPA_PERFIS[ripa.perfil] : '');
        var yR = o.y0 - (ripa.modelo === 'sobre' ? ripa.espessura : 0);
        if (ripa.modelo !== 'sobre') { yR = o.y0 - ripa.espessura; if (!cont.avisoRipaSobre && o.vidroOk) { cont.avisoRipaSobre = true; info('Frentes com menos de 20 cm ficam com ripas coladas sobre a chapa (o quadro do vazado/muxarabi não cabe).'); } }
        for (var kr = 0; kr < nR; kr++) {
          if (horiz) fab.chapa(comRef({ nome: 'Ripa', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x, y: yR, z: o.z + r0 + kr * passo, dx: o.w, dy: ripa.espessura, dz: ripa.largura, veio: 'x', fitas: ['x', 'x'], obs: obsS }));
          else fab.chapa(comRef({ nome: 'Ripa', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x + r0 + kr * passo, y: yR, z: o.z, dx: ripa.largura, dy: ripa.espessura, dz: o.h, veio: 'z', fitas: ['z', 'z'], obs: obsS }));
        }
        cont.ripas += nR;
      } else if (estilo === 'almofadada' && b) {
        // rebaixo de 4 mm usinado na chapa: almofadas separadas por "montantes" de 60 mm
        var gA = GRADES_ALMOFADA[(fr.almofada || {}).grade] || GRADES_ALMOFADA['1x1'];
        var mgA = Math.max(30, Math.min(70, o.w / 6, o.h / 6)), sepA = mgA;
        var nxA = o.w - 2 * mgA < 2 * 80 + sepA ? 1 : gA[0], nzA = o.h - 2 * mgA < gA[1] * 80 + (gA[1] - 1) * sepA ? Math.max(1, Math.floor((o.h - 2 * mgA + sepA) / (80 + sepA))) : gA[1];
        var wA = (o.w - 2 * mgA - (nxA - 1) * sepA) / nxA, hA = (o.h - 2 * mgA - (nzA - 1) * sepA) / nzA;
        if (wA > 40 && hA > 40) {
          b.rebaixos = [];
          for (var ia = 0; ia < nxA; ia++) for (var ka = 0; ka < nzA; ka++) {
            var xa = mgA + ia * (wA + sepA), za = mgA + ka * (hA + sepA);
            b.rebaixos.push({ prof: 4, pts: [[r1(xa), r1(za)], [r1(xa + wA), r1(za)], [r1(xa + wA), r1(za + hA)], [r1(xa), r1(za + hA)]] });
          }
          b.obs = (b.obs ? b.obs + ' · ' : '') + 'almofadada: ' + (nxA * nzA) + ' almofada(s) com rebaixo de 4 mm (CNC)';
          cont.almofadas = (cont.almofadas || 0) + nxA * nzA;
        }
      } else if (estilo === 'moldura') {
        var mw = Math.max(25, Math.min(60, o.w / 4, o.h / 4)), me = 6;
        fab.chapa(comRef({ nome: 'Moldura da frente', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x, y: o.y0 - me, z: o.z + o.h - mw, dx: o.w, dy: me, dz: mw, veio: 'x', fitas: ['x', 'x'] }));
        fab.chapa(comRef({ nome: 'Moldura da frente', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x, y: o.y0 - me, z: o.z, dx: o.w, dy: me, dz: mw, veio: 'x', fitas: ['x', 'x'] }));
        fab.chapa(comRef({ nome: 'Moldura da frente', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x, y: o.y0 - me, z: o.z + mw, dx: mw, dy: me, dz: o.h - 2 * mw, veio: 'z', fitas: ['z', 'z'] }));
        fab.chapa(comRef({ nome: 'Moldura da frente', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: o.x + o.w - mw, y: o.y0 - me, z: o.z + mw, dx: mw, dy: me, dz: o.h - 2 * mw, veio: 'z', fitas: ['z', 'z'] }));
      }
      if (b && raioFrente > 0) {
        // borda em arco: os 4 cantos da frente arredondados (recorte na CNC)
        var rF = Math.min(raioFrente, o.w / 2 - 1, o.h / 2 - 1);
        b.recortes = (b.recortes || []).concat([[0, 0, 1, 1], [o.w, 0, -1, 1], [o.w, o.h, -1, -1], [0, o.h, 1, -1]].map(function (c) {
          var pts = [[c[0], c[1]]];
          for (var q = 0; q <= 8; q++) { var a = Math.PI / 2 * q / 8; pts.push([c[0] + c[2] * rF * (1 - Math.sin(a)), c[1] + c[3] * rF * (1 - Math.cos(a))]); }
          return { tipo: 'arco', pts: pts.map(function (p) { return [r1(p[0]), r1(p[1])]; }) };
        }));
        cont.bordaArco = (cont.bordaArco || 0) + 1;
      }
      if (fechaduraAtual && o.meta && ['porta', 'gaveta', 'basculante'].indexOf(o.meta.tipo) >= 0) {
        var porta1 = o.meta.tipo === 'porta';
        var fxF = porta1 ? (o.meta.dobradica === 'esq' ? o.x + o.w - 45 : o.x + 25) : o.x + o.w / 2 - 10;
        var fzF = o.z + o.h - (porta1 ? 120 : 45);
        fab.objeto(comRef({ nome: 'Fechadura', grupo: 'ferragem', mat: 'metal', x: fxF, y: o.y0 - 6, z: fzF, dx: 20, dy: 6 + Tf + 15, dz: 20, obs: 'fechadura de cilindro Ø19 mm, lingueta na caixa' }));
        cont.fechaduras = (cont.fechaduras || 0) + 1;
      }
      return b;
    }

    // Dobradiça de caneco como a peça real: caneco Ø35 embutido na porta (vai com a porta) e, presos na
    // lateral (fixos), a base (calço) com furos a 37 mm da frente e o braço até o caneco.
    // Com dobradiça .skp da biblioteca, o bloco entra no lugar destas peças (encaixado pelo caneco).
    function dobradicasVisuais(px, pw, pz, ph, lado, nd, conj, refs, xLat) {
      if (estilo === 'vidro') return; // porta de vidro usa dobradiça própria do perfil de alumínio
      var nomeD = bibDob ? 'Dobradiça ' + bibDob.nome : 'Dobradiça';
      if (!isNum(xLat)) xLat = lado === 'esq' ? px + T / 2 : px + pw - T / 2;
      for (var k = 0; k < nd; k++) {
        // com travessa da cava no alto, a dobradiça de cima desce para não bater nela
        // regra: centro da dobradiça a 10 cm das pontas (distanciaDasPontas) e o resto distribuído por igual
        var dPonta = REGRAS.dobradicas.distanciaDasPontas;
        var mTop = temTravCava && pz + ph > zTop - 120 ? Math.max(dPonta, REGRAS.dobradicas.distanciaDoTopoComCava) : dPonta;
        // em porta baixa as margens encolhem (e a dobradiça nunca sai da porta nem encosta na outra)
        var mB = Math.min(dPonta, Math.max(40, ph * 0.25)), mT = Math.min(mTop, Math.max(55, ph * 0.3));
        var zz = nd === 1 ? pz + ph / 2 - 17.5 : pz + mB + Math.max(0, ph - mB - mT) * k / (nd - 1);
        zz = clamp(zz, pz + 35, pz + ph - 40);
        // furo do caneco a 4,5 mm da borda da porta (padrão de furação: 3 a 6 mm; centro a 22 mm)
        var xc = lado === 'esq' ? px + 4.5 : px + pw - 4.5 - 35;
        var yBack = embutida ? Tf : 0;
        var r0 = { vao: refs.vao, col: refs.col, secao: refs.secao };
        var circ = [];
        for (var kc = 0; kc < 24; kc++) { var ac = kc * Math.PI / 12; circ.push([r1(17.5 + 17.5 * Math.cos(ac)), r1(17.5 + 17.5 * Math.sin(ac))]); }
        // bloco do fabricante (.skp): encaixado pelo caneco no furo da porta (o Ruby acha o caneco no bloco);
        // se não der, ficam o caneco, a base e o braço desenhados abaixo
        var troca = bibDob && !spec.leve ? bibDob.id : null;
        fab.objeto(Object.assign({ nome: nomeD + ' (caneco)', grupo: 'ferragem', mat: 'metal', x: xc, y: yBack - 11, z: zz - 17.5, dx: 35, dy: 11, dz: 35, conj: conj, forma: spec.leve ? null : { plano: 'xz', pts: circ },
          biblio: troca ? { id: bibDob.id, modo: 'dobradica', alvo: { x: r1(xc + 17.5), y: yBack, z: r1(zz) }, sinal: lado === 'esq' ? -1 : 1, lateral: r1(xLat), recuo: r1(lado === 'esq' ? xc + 17.5 - px : px + pw - xc - 17.5) } : null }, r0));
        if (spec.leve) continue;
        var eB = 10; // base (calço) saindo 10 mm da lateral
        var xB = lado === 'esq' ? xLat : xLat - eB;
        fab.objeto(Object.assign({ nome: nomeD + ' (base na lateral)', grupo: 'ferragem', mat: 'metal', x: xB, y: yBack + 17, z: zz - 25, dx: eB, dy: 40, dz: 50, obs: 'Parafusada na lateral · furos a 37 mm da frente', trocaPorBib: troca }, r0));
        var xa0 = lado === 'esq' ? xLat + eB : xc + 17.5, xa1 = lado === 'esq' ? xc + 17.5 : xLat - eB;
        if (xa1 - xa0 > 1) fab.objeto(Object.assign({ nome: nomeD + ' (braço)', grupo: 'ferragem', mat: 'metal', x: xa0, y: yBack + 1.5, z: zz - 7, dx: xa1 - xa0, dy: 10, dz: 14, trocaPorBib: troca }, r0));
      }
    }

    // Dobradiças do basculante: no alto da porta, presas embaixo do tampo do vão (o braço sobe até ele).
    // Mesmo desenho e mesmo encaixe do bloco .skp da biblioteca que as portas de giro, girado para cima.
    function dobradicasTopo(px, pw, zTopo, nd, conj, refs, zApoio) {
      if (estilo === 'vidro') return;
      var nomeD = bibDob ? 'Dobradiça ' + bibDob.nome : 'Dobradiça';
      var yBack = embutida ? Tf : 0;
      var zc = zTopo - 22; // centro do caneco a 22 mm da borda de cima (furo a 4,5 mm)
      if (!isNum(zApoio)) zApoio = zTopo + g;
      var circ = [];
      for (var kc = 0; kc < 24; kc++) { var ac = kc * Math.PI / 12; circ.push([r1(17.5 + 17.5 * Math.cos(ac)), r1(17.5 + 17.5 * Math.sin(ac))]); }
      // com travessa da cava embaixo do tampo, a base vai atrás dela
      var troca = bibDob && !spec.leve ? bibDob.id : null;
      for (var k = 0; k < nd; k++) {
        var xx = nd === 1 ? px + pw / 2 : px + 90 + (pw - 180) * k / (nd - 1);
        var r0 = { vao: refs.vao, col: refs.col, secao: refs.secao };
        fab.objeto(Object.assign({ nome: nomeD + ' (caneco)', grupo: 'ferragem', mat: 'metal', x: r1(xx - 17.5), y: yBack - 11, z: r1(zc - 17.5), dx: 35, dy: 11, dz: 35, conj: conj, forma: spec.leve ? null : { plano: 'xz', pts: circ },
          biblio: troca ? { id: bibDob.id, modo: 'dobradica', eixo: 'z', alvo: { x: r1(xx), y: yBack, z: r1(zc) }, sinal: 1, lateral: r1(zApoio), recuo: 22 } : null }, r0));
        if (spec.leve) continue;
        fab.objeto(Object.assign({ nome: nomeD + ' (base no tampo)', grupo: 'ferragem', mat: 'metal', x: r1(xx - 25), y: yBack + (temTravCava ? 60 : 17), z: r1(zApoio - 10), dx: 50, dy: 40, dz: 10, obs: 'Parafusada embaixo do tampo · furos a 37 mm da frente', trocaPorBib: troca }, r0));
        if (!temTravCava && zApoio - 10 - zc > 1) fab.objeto(Object.assign({ nome: nomeD + ' (braço)', grupo: 'ferragem', mat: 'metal', x: r1(xx - 7), y: yBack + 1.5, z: r1(zc), dx: 14, dy: 10, dz: r1(zApoio - 10 - zc), trocaPorBib: troca }, r0));
      }
    }

    // Corrediça telescópica de extração total (46 × 12,7 mm, aço 1,2 mm), com os 3 perfis da peça real:
    //  - perfil fixo (em "C"), parafusado na lateral do móvel;
    //  - perfil intermediário, que corre dentro do fixo e anda metade do curso;
    //  - perfil interno, parafusado na lateral da gaveta.
    // Folga total de 12,5 mm entre a lateral do móvel e a lateral da gaveta.
    function perfilC(w, h, t, abreParaMais) {
      // seção em "C" no plano xz (x = espessura do conjunto, z = altura); abre para +x ou para −x
      var pts = [[0, 0], [w, 0], [w, t], [t, t], [t, h - t], [w, h - t], [w, h], [0, h]];
      return abreParaMais ? pts : pts.map(function (q) { return [r1(w - q[0]), q[1]]; });
    }
    function corredicasVisuais(xL, xR, zc, y0, len, conj, refs, hMax) {
      var h = Math.max(27, Math.min(45, hMax || 45));
      var r = { vao: refs.vao, col: refs.col, secao: refs.secao };
      if (bibCorr && spec.gavetas.corredica !== 'oculta') {
        // corrediça da biblioteca: ocupa os 12,5 mm de folga, no comprimento da corrediça. Funciona como a
        // de verdade: o perfil junto da lateral fica no móvel, o do meio anda a metade e o de dentro sai com a gaveta.
        var cjB = fab.conjuntos.filter(function (c) { return c.id === conj; })[0];
        var meioB = cjB ? fab.conjunto({ nome: 'Corrediça (perfil intermediário)', tipo: 'corre', curso: -Math.round(cjB.curso / 2), pai: conj, segue: true, vao: refs.vao, col: refs.col, secao: refs.secao }) : null;
        [[xL, 1], [xR, -1]].forEach(function (ld) {
          var fC = +bibCorr.folga > 0 ? +bibCorr.folga : 12.5;
          fab.objeto(Object.assign({ nome: 'Corrediça ' + bibCorr.nome, grupo: 'ferragem', mat: 'metal', x: ld[1] > 0 ? ld[0] : ld[0] - fC, y: y0, z: zc, dx: fC, dy: len, dz: h,
            biblio: bibDe(bibCorr, { encaixe: 'esticar', longo: 'y', virar: ld[1] > 0 ? !!bibCorr.virar : !bibCorr.virar,
              mover: { tipo: 'trilho', eixo: 'x', parede: ld[1] > 0 ? 'min' : 'max', movel: conj, meio: meioB } }) }, r));
        });
        return;
      }
      if (spec.leve) {
        // modo leve: um bloco fixo e um móvel por lado (bem menos geometria)
        [[xL, 1], [xR, -1]].forEach(function (ld) {
          fab.objeto(Object.assign({ nome: 'Corrediça telescópica (perfil fixo)', grupo: 'ferragem', mat: 'metal', x: ld[1] > 0 ? ld[0] : ld[0] - 6.2, y: y0, z: zc, dx: 6.2, dy: len, dz: h }, r));
          fab.objeto(Object.assign({ nome: 'Corrediça telescópica (perfil interno)', grupo: 'ferragem', mat: 'metal', x: ld[1] > 0 ? ld[0] + 6.2 : ld[0] - 12.5, y: y0, z: zc + 5, dx: 6.3, dy: len, dz: h - 10, conj: conj }, r));
        });
        return;
      }
      var cj = fab.conjuntos.filter(function (c) { return c.id === conj; })[0];
      // o intermediário segue a gaveta, voltando metade do curso: no fim anda só a metade
      var meio = cj ? fab.conjunto({ nome: 'Corrediça (perfil intermediário)', tipo: 'corre', curso: -Math.round(cj.curso / 2), pai: conj, segue: true, vao: refs.vao, col: refs.col, secao: refs.secao }) : conj;
      var t = 1.2;
      // seções encaixadas (esquerda; a direita é espelhada): o metal de um perfil corre dentro do
      // outro sem encostar — fixo x 0–6,4 · intermediário x 1,6–9,0 · interno x 3,6–12,5 (lado da gaveta)
      [[xL, 1], [xR, -1]].forEach(function (lado) {
        var b = lado[0], sg = lado[1];
        function px(a, w) { return sg > 0 ? b + a : b - a - w; }
        fab.objeto(Object.assign({ nome: 'Corrediça telescópica (perfil fixo)', grupo: 'ferragem', mat: 'metal', x: px(0, 6.4), y: y0, z: zc, dx: 6.4, dy: len, dz: h, forma: { plano: 'xz', pts: perfilC(6.4, h, t, sg > 0) } }, r));
        fab.objeto(Object.assign({ nome: 'Corrediça telescópica (perfil intermediário)', grupo: 'ferragem', mat: 'metal', x: px(1.6, 7.4), y: y0 + 8, z: zc + 3, dx: 7.4, dy: len - 16, dz: h - 6, conj: meio, forma: { plano: 'xz', pts: perfilC(7.4, h - 6, t, sg > 0) } }, r));
        fab.objeto(Object.assign({ nome: 'Corrediça telescópica (perfil interno)', grupo: 'ferragem', mat: 'metal', x: px(3.6, 8.9), y: y0, z: zc + 6, dx: 8.9, dy: len - 4, dz: h - 12, conj: conj, forma: { plano: 'xz', pts: perfilC(8.9, h - 12, t, sg < 0) } }, r));
      });
    }

    // corrediça pela tabela: o maior comprimento comercial que cabe, já descontada a folga do fundo
    // (quem chama passa a profundidade livre; folgaFundoC fica atrás da corrediça)
    var folgaFundoC = REGRAS.corredicas.folgaFundo;
    function compCorredica(disp) {
      var c = REGRAS.corredicas.comprimentos.filter(function (v) { return v <= disp + 1e-6; });
      return c.length ? c[c.length - 1] : 0;
    }

    vaosM.forEach(function (vm) {
      var vi = vm.idx;
      var nS = vm.secoes.length;
      var colIdx0 = vm.colunas[0].idx;
      vm.secoes.forEach(function (sm) {
        var j = sm.idx, cfg = sm.cfg;
        var ref = { vao: vi, col: colIdx0, secao: j };
        matFrenteAtual = cfg.frente2 && spec.materiais.frente2 ? 'frente2' : 'frente';
        fechaduraAtual = !!cfg.fechadura;
        usarEstilo(cfg);
        var rot = 'Coluna ' + (colIdx0 + 1) + (nS > 1 ? ', faixa ' + (j + 1) : '');
        if (cfg.cooktop && j === nS - 1) {
          R.eletros.push({ tipo: 'Cooktop', col: colIdx0, largura: vm.largInt, altura: 0, prof: D, recomendado: 'recorte no tampo conforme o manual; 8–10 cm livres embaixo', obs: 'Primeira gaveta rasa (talheres) ou frente falsa; tomada/gás no módulo, longe da caixa de embutir.' });
          if (cfg.tipo === 'gavetas' && cfg.itens && cfg.itens.length) info(rot + ': cooktop em cima: a gaveta de cima fica rasa (os 8–10 cm de baixo do cooktop ficam livres).', ref);
          if (vm.largInt < 560) aviso(rot + ': módulo de ' + fmtCm(vm.largInt) + ' para cooktop. Por quê: cooktop de 4 bocas pede módulo de 60 cm (5 bocas, 75–90 cm).', ref);
        }
        var refs = { vao: vi, col: colIdx0, secao: j };

        if (j < nS - 1) {
          fab.chapa({ nome: 'Prateleira fixa', grupo: 'caixa', mat: matInt, eixoEsp: 'z',
            x: vm.il, y: yInt, z: sm.z1 - T / 2, dx: vm.largInt, dy: profUtil - yInt, dz: T, veio: 'x', fitas: ['x'], vao: vi, col: colIdx0, secao: j, obs: 'Estrutural' });
          cont.prateleirasFixas++;
        }

        var extEsq = vi === 0, extDir = vi === nV - 1, extBaixo = j === 0, extTopo = j === nS - 1;
        var itCorre = (temTravCava && extTopo) ? Math.min(sm.it, topoTravCava - 3) : sm.it; // topo livre para o que corre
        var folgaTopoCorre = (temTravCava && extTopo) ? 2 : 15;
        // região de cobertura de toda a faixa
        var reg;
        if (embutida) {
          var fe = fr.folgaEmbutida;
          reg = { x0: vm.il + fe, x1: vm.ir - fe, z0: sm.ib + fe, z1: sm.it - fe, y0: 0 };
        } else {
          reg = { x0: vm.x0 + (extEsq ? (cantosArred ? raioC + g / 2 : 0) : g / 2), x1: vm.x1 - (extDir ? (cantosArred ? raioC + g / 2 : 0) : g / 2),
            z0: sm.z0 + (extBaixo ? 0 : g / 2), z1: sm.z1 - (extTopo ? folgaTopoF : g / 2), y0: -Tf };
        }
        if (pux.tipo === 'passante' && !embutida) {
          var posP = pux.posicao === 'auto' ? (aereoLike ? 'base' : 'topo') : pux.posicao;
          if (posP === 'base' && extBaixo) reg.z0 -= pux.passa;
          if (posP === 'topo' && extTopo) {
            if (tipo === 'balcao' || tipo === 'gabinete') { if (j === nS - 1 && vi === 0) info('Porta passante no topo de balcão encosta no tampo: prefira cava ou passante na base.'); }
            else reg.z1 += pux.passa;
          }
        }
        var regW = reg.x1 - reg.x0, regH = reg.z1 - reg.z0;
        var veioF = fr.veio === 'horizontal' ? 'x' : 'z';
        // tipo pela montagem (tabela): a porta cobre a lateral toda (sobreposta), divide a chapa com a
        // vizinha (meia sobreposta, na divisória) ou fica dentro da caixa (embutida)
        function tipoHinge(lado, interno) {
          var tpm = REGRAS.dobradicas.tipoPorMontagem;
          if (embutida) return tpm.embutida;
          if (interno) return tpm.meiaSobreposta;
          var ext = lado === 'esq' ? extEsq : (lado === 'dir' ? extDir : (lado === 'topo' ? extTopo : true));
          return ext ? tpm.sobreposta : tpm.meiaSobreposta;
        }
        var nomeHinge = { reta: 'reta', curva: 'curva', superCurva: 'super curva' };

        // alturas das prateleiras: escolhidas (mm do piso interno do vão até a face de cima) ou iguais
        function alturasPrat(n, itop) {
          var bruto = cfg.pratAlturas || [], alt = [];
          for (var ka = 0; ka < n; ka++) alt.push(Number(bruto[ka]));
          var out = [], hm = itop - sm.ib, lo = T + 40, hi = hm - 40;
          if (hi < lo) { if (n > 0) aviso(rot + ': vão baixo demais para prateleira (' + fmtCm(hm) + ').', ref); return []; }
          for (var k = 1; k <= n; k++) {
            var auto = hm * k / (n + 1) + T / 2;
            var v = isNum(alt[k - 1]) && alt[k - 1] > 0 ? alt[k - 1] : auto;
            out.push(clamp(v, lo, hi));
          }
          out.sort(function (a, b) { return a - b; });
          // duas prateleiras no mesmo lugar (vão pequeno para tantas): fica uma só
          var antes = out.length;
          out = out.filter(function (a, i) { return i === 0 || a - out[i - 1] >= T + 10; });
          for (var i2 = 1; i2 < out.length; i2++) if (out[i2] - out[i2 - 1] < T + 10) out.splice(i2--, 1);
          if (out.length < antes) aviso(rot + ': cabem só ' + out.length + ' prateleira(s) neste vão (pediu ' + antes + ').', ref);
          for (var q = 1; q < out.length; q++) if (out[q] - out[q - 1] < T + 40) { aviso(rot + ': prateleiras com só ' + fmtCm(out[q] - out[q - 1] - T) + ' de vão entre elas. Por quê: abaixo de 4 cm não cabe nada nem a mão.', ref); break; }
          return out;
        }
        function prateleirasMoveis(n, topoLim) {
          if (vm.cuba) return;
          var itop = isNum(topoLim) ? Math.min(topoLim, sm.it) : sm.it;
          var pd = profUtil - yInt - spec.prateleiras.recuo;
          // divisória interna (atrás das portas): posição em mm a partir da lateral esquerda interna
          var faixas = [[vm.il, vm.ir]];
          if (cfg.divOn) {
            var posD = isNum(cfg.divInterna) && cfg.divInterna > 0 ? cfg.divInterna : vm.largInt / 2; // padrão: no meio
            var xd = clamp(vm.il + posD - T / 2, vm.il + 100, vm.ir - 100 - T);
            fab.chapa({ nome: 'Divisória interna', grupo: 'caixa', mat: matInt, eixoEsp: 'x', x: xd, y: yInt + spec.prateleiras.recuo, z: sm.ib, dx: T, dy: pd, dz: itop - sm.ib,
              veio: 'z', fitas: ['z'], vao: vi, col: colIdx0, secao: j, obs: 'Fixa por cavilhas na base e no topo do vão' });
            faixas = [[vm.il, xd], [xd + T, vm.ir]];
            if (Math.min(xd - vm.il, vm.ir - xd - T) < 150) aviso(rot + ': a divisória interna deixa um lado com menos de 15 cm. Por quê: vão estreito demais para guardar e para a mão.', ref);
          }
          if (n <= 0) return;
          var alts = alturasPrat(n, itop);
          faixas.forEach(function (fx) {
            var pw = fx[1] - fx[0] - 2 * spec.prateleiras.folga;
            alts.forEach(function (a) {
              fab.chapa({ nome: 'Prateleira', grupo: 'caixa', mat: matInt, eixoEsp: 'z',
                x: fx[0] + spec.prateleiras.folga, y: yInt + spec.prateleiras.recuo, z: sm.ib + a - T, dx: pw, dy: pd, dz: T,
                veio: 'x', fitas: ['x'], vao: vi, col: colIdx0, secao: j, obs: 'Móvel (4 pinos) · ' + Math.round(a) + ' mm do piso do vão' });
              cont.prateleirasMoveis++;
            });
            if (fx[1] - fx[0] > 800) { vaosLargosPrat.push(colIdx0); maxVaoPrat = Math.max(maxVaoPrat, vm.largInt); }
          });
        }
        // tubo oval 30 × 15 mm entre dois suportes (flanges) parafusados nas laterais: nada solto no ar
        function tuboCabideiro(zt, obs) {
          var yc = (yInt + profUtil) / 2, fl = 3, oval = [];
          for (var ko = 0; ko < 16; ko++) { var ao = ko * Math.PI / 8; oval.push([r1(7.5 + 7.5 * Math.cos(ao)), r1(15 + 15 * Math.sin(ao))]); }
          var r0 = { vao: vi, col: colIdx0, secao: j };
          fab.objeto(Object.assign({ nome: 'Tubo cabideiro oval', grupo: 'ferragem', mat: 'metal', x: vm.il + fl, y: yc - 7.5, z: zt - 30, dx: vm.largInt - 2 * fl, dy: 15, dz: 30, forma: spec.leve ? null : { plano: 'yz', pts: oval }, obs: obs + ' · tubo oval 30 × 15 mm' }, r0));
          [vm.il, vm.ir - fl].forEach(function (xs) {
            fab.objeto(Object.assign({ nome: 'Suporte do cabideiro', grupo: 'ferragem', mat: 'metal', x: xs, y: yc - 22, z: zt - 45, dx: fl, dy: 44, dz: 60, obs: 'Flange parafusada na lateral (2 parafusos)' }, r0));
          });
          if (vm.largInt > 1000) info(rot + ': cabideiro com ' + fmtCm(vm.largInt) + ' de vão: ponha um suporte central de teto no meio (o tubo enverga com peso).', ref);
        }
        function cabideiro() {
          var zt = sm.it - 60;
          tuboCabideiro(zt, 'Cabideiro');
          cont.cabideiroMm += vm.largInt; cont.suportesCabideiro += 2;
          if (sm.altInt < 900) aviso(rot + ': cabideiro com ' + fmtCm(sm.altInt) + ' de altura interna (camisas pedem ~100 cm; vestidos longos ~150 cm).', ref);
          if (profUtil < 520) aviso(rot + ': profundidade útil de ' + fmtCm(profUtil) + ' é pouca para cabides (ideal ≥ 55 cm).', ref);
        }
        // Coifa embutida no aéreo: o aparelho embaixo (a base leva o recorte dele), o duto subindo pelo meio
        // do vão e furo no topo para ele passar. Medidas do aparelho editáveis (confira no manual da coifa).
        function coifaEmbutida() {
          var cf = deepMerge({ largura: 520, profundidade: 280, altura: 160, duto: 150 }, cfg.coifa || {});
          var cw = Math.min(cf.largura, vm.largInt - 10), cd = Math.min(cf.profundidade, profUtil - yInt - 10), ch = Math.min(cf.altura, sm.altInt - 60);
          var cx0 = vm.il + (vm.largInt - cw) / 2, cy0 = yInt + (profUtil - yInt - cd) / 2;
          fab.objeto({ nome: 'Coifa embutida', grupo: 'ferragem', mat: 'metal', x: cx0, y: cy0, z: sm.ib - T, dx: cw, dy: cd, dz: ch + T, vao: vi, col: colIdx0, secao: j, obs: 'Conforme o fabricante · a base leva recorte de ' + Math.round(cw) + ' × ' + Math.round(cd) + ' mm' });
          if (cf.tipo === 'depurador') {
            R.elementos.push({ tipo: 'coifa', nome: 'Depurador embutido', col: colIdx0, texto: 'Depurador de ' + Math.round(cw) + ' × ' + Math.round(cd) + ' mm na base do aéreo, recirculação (sem duto): deixe a saída de ar livre por cima ou pela frente.' });
            cont.coifas = (cont.coifas || []).concat([{ w: cw, d: cd, duto: 0, dep: true }]);
            fab.lista.forEach(function (p) { if (/^Base/.test(p.nome) && p.x <= cx0 + cw / 2 && p.x + p.dx >= cx0 + cw / 2) p.obs = (p.obs ? p.obs + ' · ' : '') + 'recorte ' + Math.round(cw) + ' × ' + Math.round(cd) + ' mm p/ depurador'; });
            return;
          }
          var dd = clamp(cf.duto, 100, 200), dcx = cx0 + cw / 2, dcy = cy0 + cd / 2;
          var circ = []; for (var kq = 0; kq < 20; kq++) { var aq = kq * Math.PI / 10; circ.push([r1(dd / 2 + dd / 2 * Math.cos(aq)), r1(dd / 2 + dd / 2 * Math.sin(aq))]); }
          var zDuto = sm.ib + ch, sobe = extTopo ? zTop - zDuto + 40 : sm.it - zDuto;
          if (!extTopo) aviso(rot + ': a coifa não está na faixa de cima: o duto precisa atravessar as faixas acima (preveja furo Ø' + (dd + 10) + ' nas peças).', ref);
          fab.objeto({ nome: 'Duto da coifa Ø' + dd, grupo: 'ferragem', mat: 'metal', x: dcx - dd / 2, y: dcy - dd / 2, z: zDuto, dx: dd, dy: dd, dz: sobe, vao: vi, col: colIdx0, secao: j, forma: { plano: 'xy', pts: circ }, obs: 'Sai pelo topo do móvel até a saída do forro/parede' });
          cont.coifas = (cont.coifas || []).concat([{ w: cw, d: cd, duto: dd }]);
          // furo no topo e recorte na base (anotados nas peças; o furo do topo é desenhado)
          fab.lista.forEach(function (p) {
            if (extTopo && /^Topo/.test(p.nome) && p.x <= dcx && p.x + p.dx >= dcx) {
              p.furo = { eixo: 'z', x: r1(dcx - p.x), y: r1(dcy - p.y), d: dd + 10 };
              p.obs = (p.obs ? p.obs + ' · ' : '') + 'furo Ø' + (dd + 10) + ' p/ duto da coifa';
            }
            if (/^Base/.test(p.nome) && p.x <= dcx && p.x + p.dx >= dcx) p.obs = (p.obs ? p.obs + ' · ' : '') + 'recorte ' + Math.round(cw) + ' × ' + Math.round(cd) + ' mm p/ coifa';
            // coifa numa faixa de baixo: a prateleira fixa embaixo leva o recorte do aparelho e as de cima o furo do duto
            if (/^Prateleira fixa/.test(p.nome) && p.x <= dcx && p.x + p.dx >= dcx) {
              if (Math.abs(p.z - (sm.ib - T)) < 1) p.obs = (p.obs ? p.obs + ' · ' : '') + 'recorte ' + Math.round(cw) + ' × ' + Math.round(cd) + ' mm p/ coifa';
              else if (p.z > zDuto && p.z < zDuto + sobe) p.obs = (p.obs ? p.obs + ' · ' : '') + 'furo Ø' + (dd + 10) + ' p/ duto da coifa';
            }
          });
          R.elementos.push({ tipo: 'coifa', nome: 'Coifa embutida', col: colIdx0, texto: 'Coifa de ' + Math.round(cw) + ' × ' + Math.round(cd) + ' mm na base do aéreo, duto Ø' + dd + ' mm saindo por furo no topo. Confirme as medidas no manual do aparelho.' });
          if (tipo !== 'aereo') aviso(rot + ': coifa embutida é para armário aéreo sobre o cooktop.', ref);
        }
        function interior() {
          if (Array.isArray(cfg.interno) && cfg.interno.length) return interiorModulos(cfg.interno);
          if (cfg.interior === 'cabideiro') cabideiro();
          else if (cfg.interior === 'prateleiras') prateleirasMoveis(cfg.prateleiras);
          else if (cfg.interior === 'giratorio') giratorio();
        }
        // giratório de canto: bandejas em meia-lua (canto reto) ou três quartos (canto em L) num eixo
        function giratorio() {
          var tresQ = cfg.giratorio === 'tres', rG = Math.min(vm.largInt, profUtil - yInt) / (tresQ ? 1.1 : 2) - 10;
          if (rG < 180) { aviso(rot + ': giratório de canto pede pelo menos 40 cm de vão (tem ' + fmtCm(vm.largInt) + ').', ref); return; }
          var cxg = tresQ ? vm.il + 20 + rG : (vm.il + vm.ir) / 2, cyg = tresQ ? yInt + 20 + rG : yInt + 20 + rG;
          var a0 = tresQ ? Math.PI / 2 : 0, a1 = tresQ ? 2 * Math.PI : Math.PI, pts = [[rG, rG]];
          for (var q = 0; q <= 16; q++) { var a = a0 + (a1 - a0) * q / 16; pts.push([rG + Math.cos(a) * rG, rG - Math.sin(a) * rG]); }
          pts = pts.map(function (p) { return [r1(p[0]), r1(p[1])]; });
          [0.25, 0.7].forEach(function (f) {
            fab.objeto({ nome: 'Bandeja giratória ' + (tresQ ? 'três quartos' : 'meia-lua'), grupo: 'ferragem', mat: 'plastico', x: cxg - rG, y: cyg - rG, z: sm.ib + (sm.it - sm.ib) * f, dx: 2 * rG, dy: 2 * rG, dz: 25, vao: vi, col: colIdx0, secao: j, forma: { plano: 'xy', pts: pts }, obs: 'bandeja Ø' + Math.round(2 * rG) + ' mm' });
          });
          fab.objeto({ nome: 'Eixo do giratório', grupo: 'ferragem', mat: 'metal', x: cxg - 12, y: cyg - 12, z: sm.ib, dx: 25, dy: 25, dz: sm.it - sm.ib, vao: vi, col: colIdx0, secao: j });
          cont.giratorios = (cont.giratorios || []).concat([tresQ ? 'três quartos' : 'meia-lua']);
        }

        // Interior montado por módulos, de baixo para cima, separados por prateleiras fixas.
        // Altura de cada módulo: a digitada; senão a recomendada (gavetas, sapateira, cabideiro);
        // prateleiras, maleiro e vazio dividem o que sobra.
        function interiorModulos(lista) {
          if (vm.cuba) { info(rot + ': módulo da cuba fica livre para o sifão (o interior por módulos não se aplica).', ref); return; }
          var mods = lista.map(function (m) { return { tipo: MODULOS_INTERNOS[m.tipo] ? m.tipo : 'prateleiras', qtd: +m.qtd || 0, uso: USOS_CABIDEIRO[m.uso] ? m.uso : 'medio', altura: +m.altura > 0 ? +m.altura : 0 }; });
          var tot = sm.it - sm.ib, nDiv = mods.length - 1;
          function pref(m) {
            if (m.tipo === 'gavetas') return (m.qtd || 2) * REC_INTERNO.gaveta;
            if ((m.tipo === 'sapateira' || m.tipo === 'sapDesl') && m.qtd) return m.qtd * REC_INTERNO.sapateira;
            if (m.tipo === 'cabideiro') return USOS_CABIDEIRO[m.uso].altura;
            if (m.tipo === 'calceiro') return REC_INTERNO.calceiro;
            if (m.tipo === 'cabBasc') return 1000;
            if (m.tipo === 'tabua') return 120;
            if (m.tipo === 'pratDesl' && m.qtd) return m.qtd * 180;
            return 0; // flexível
          }
          var hs = mods.map(function (m) { return m.altura || pref(m); });
          var flex = mods.map(function (m, k) { return !m.altura && !pref(m); });
          var soma = hs.reduce(function (a, b) { return a + b; }, 0);
          var sobra = tot - nDiv * T - soma, nFlex = flex.filter(Boolean).length;
          if (sobra >= 0) {
            if (nFlex) hs = hs.map(function (h, k) { return flex[k] ? sobra / nFlex : h; });
            else { // sem módulo flexível: a sobra vai para o cabideiro de cima (ou o último módulo)
              var kc = -1; mods.forEach(function (m, k) { if (m.tipo === 'cabideiro' && !m.altura) kc = k; });
              if (kc < 0) kc = mods.length - 1;
              hs[kc] += sobra;
            }
          } else {
            aviso(rot + ': os módulos internos somam ' + fmtCm(soma + nDiv * T) + ' e o vão tem ' + fmtCm(tot) + '. Por quê: não cabe tudo; as alturas foram reduzidas na proporção. Tire um módulo ou diminua as alturas.', ref);
            var fator = (tot - nDiv * T) / Math.max(1, soma);
            hs = hs.map(function (h) { return Math.max(60, h * fator); });
          }
          var pd = profUtil - yInt - spec.prateleiras.recuo;
          var z = sm.ib;
          mods.forEach(function (m, k) {
            var h = hs[k];
            moduloInterno(m, z, z + h);
            R.elementos.push({ tipo: 'modulo', nome: MODULOS_INTERNOS[m.tipo] + (m.tipo === 'cabideiro' ? ' ' + m.uso : ''), col: colIdx0, vao: vi, x0: vm.il, x1: vm.ir, z0: z, z1: z + h,
              texto: MODULOS_INTERNOS[m.tipo] + (m.tipo === 'cabideiro' ? ' ' + USOS_CABIDEIRO[m.uso].nome : '') + ' · ' + fmtCm(h) + ' de altura livre' });
            z += h;
            if (k < mods.length - 1) {
              fab.chapa({ nome: 'Prateleira fixa', grupo: 'caixa', mat: matInt, eixoEsp: 'z', x: vm.il, y: yInt + spec.prateleiras.recuo, z: z, dx: vm.largInt, dy: pd, dz: T,
                veio: 'x', fitas: ['x'], vao: vi, col: colIdx0, secao: j, obs: 'Fixa (cavilha) · divide os módulos internos' });
              z += T;
            }
          });
        }
        function moduloInterno(m, z0, z1) {
          var h = z1 - z0, pd = profUtil - yInt - spec.prateleiras.recuo;
          var r0 = { vao: vi, col: colIdx0, secao: j };
          if (m.tipo === 'prateleiras' || m.tipo === 'maleiro') {
            var n = m.tipo === 'maleiro' ? (m.qtd || 0) : (m.qtd || Math.max(0, Math.round(h / REC_INTERNO.prateleira) - 1));
            for (var k = 1; k <= n; k++) {
              var zc = z0 + h * k / (n + 1) - T / 2;
              fab.chapa(Object.assign({ nome: 'Prateleira', grupo: 'caixa', mat: matInt, eixoEsp: 'z', x: vm.il + spec.prateleiras.folga, y: yInt + spec.prateleiras.recuo, z: zc, dx: vm.largInt - 2 * spec.prateleiras.folga, dy: pd, dz: T,
                veio: 'x', fitas: ['x'], obs: 'Móvel (4 pinos)' }, r0));
              cont.prateleirasMoveis++;
            }
            if (vm.largInt > 800 && n) { vaosLargosPrat.push(colIdx0); maxVaoPrat = Math.max(maxVaoPrat, vm.largInt); }
          } else if (m.tipo === 'sapateira') {
            // prateleiras a cada ~19 cm com barra na frente para o salto não escorregar
            var ns = m.qtd || Math.max(1, Math.floor(h / REC_INTERNO.sapateira));
            var passoS = h / ns;
            for (var q = 0; q < ns; q++) {
              var zs = z0 + q * passoS;
              if (q > 0) fab.chapa(Object.assign({ nome: 'Prateleira', grupo: 'caixa', mat: matInt, eixoEsp: 'z', x: vm.il + spec.prateleiras.folga, y: yInt + spec.prateleiras.recuo, z: zs - T, dx: vm.largInt - 2 * spec.prateleiras.folga, dy: pd, dz: T,
                veio: 'x', fitas: ['x'], obs: 'Sapateira (4 pinos)' }, r0));
              fab.objeto(Object.assign({ nome: 'Barra da sapateira', grupo: 'ferragem', mat: 'metal', x: vm.il + 12, y: yInt + spec.prateleiras.recuo + 30, z: zs + 35, dx: vm.largInt - 24, dy: 10, dz: 10, obs: 'Fixa nas prateleiras, livre das dobradiças' }, r0));
            }
            cont.sapateiras = (cont.sapateiras || 0) + ns;
            if (passoS < 150) aviso(rot + ': sapateira com ' + fmtCm(passoS) + ' por nível. Por quê: abaixo de 15 cm só cabe rasteirinha; tênis e botinhas pedem 18 a 20 cm.', ref);
          } else if (m.tipo === 'pratDesl') {
            // prateleiras deslizantes com frente baixa (bandeja), em corrediças, afastadas da dobradiça
            var calP = 25, nPd = m.qtd || Math.max(1, Math.floor(h / 180)), yP = yInt + 20, lenP = compCorredica(profUtil - yP - folgaFundoC);
            if (!lenP) { erro(rot + ': profundidade insuficiente para prateleira deslizante.', ref); return; }
            [vm.il, vm.ir - calP].forEach(function (xc0) { fab.chapa(Object.assign({ nome: 'Calço da prateleira deslizante', grupo: 'caixa', mat: matInt, eixoEsp: 'x', x: xc0, y: yP, z: z0, dx: calP, dy: profUtil - yP - 5, dz: h, veio: 'y', fitas: ['y'], obs: 'Afasta da dobradiça' }, r0)); });
            for (var qp = 0; qp < nPd; qp++) {
              var zp = z0 + qp * (h / nPd) + 20, cjP = fab.conjunto({ nome: 'Prateleira deslizante ' + (qp + 1), tipo: 'corre', curso: Math.round(lenP * 0.85), vao: vi, col: colIdx0, secao: j });
              var xp0 = vm.il + calP + 12.5, wp = vm.largInt - 2 * calP - 25;
              fab.chapa({ nome: 'Prateleira deslizante', grupo: 'caixa', mat: matInt, eixoEsp: 'z', x: xp0, y: yP, z: zp, dx: wp, dy: lenP, dz: T, veio: 'x', fitas: ['x'], vao: vi, col: colIdx0, secao: j, conj: cjP, obs: 'Corrediça telescópica ' + lenP + ' mm' });
              fab.chapa({ nome: 'Frente da prateleira deslizante', grupo: 'caixa', mat: matInt, eixoEsp: 'y', x: xp0, y: yP - T, z: zp, dx: wp, dy: T, dz: 60, veio: 'x', fitas: ['x'], vao: vi, col: colIdx0, secao: j, conj: cjP, obs: 'Frente de 6 cm (puxa por ela)' });
              cont.pratDesl = (cont.pratDesl || 0) + 1;
            }
          } else if (m.tipo === 'pratVidro') {
            // prateleiras de vidro 6 mm sobre suportes (deixam a luz passar; boas com LED)
            var nVd = m.qtd || Math.max(1, Math.round(h / REC_INTERNO.prateleira) - 1);
            for (var kv = 1; kv <= nVd; kv++) {
              fab.objeto(Object.assign({ nome: 'Prateleira de vidro 6 mm', grupo: 'caixa', mat: 'vidro', x: vm.il + 3, y: yInt + spec.prateleiras.recuo, z: z0 + h * kv / (nVd + 1) - 3, dx: vm.largInt - 6, dy: pd, dz: 6, obs: 'Vidro temperado 6 mm, bordas lapidadas, 4 suportes' }, r0));
              cont.pratVidro = (cont.pratVidro || 0) + 1;
            }
            if (vm.largInt > 800) aviso(rot + ': prateleira de vidro com ' + fmtCm(vm.largInt) + '. Por quê: vidro 6 mm verga acima de 80 cm com peso; use 8 mm ou divida o vão.', ref);
          } else if (m.tipo === 'cabBasc') {
            // cabideiro basculante (aéreo de closet): o tubo desce até a mão puxando a alça
            var zCb = z1 - 80;
            fab.objeto(Object.assign({ nome: 'Cabideiro basculante (mecanismo)', grupo: 'ferragem', mat: 'metal', x: vm.il, y: yInt + pd / 2 - 40, z: zCb - 250, dx: 30, dy: 80, dz: 300, obs: 'mecanismo lateral com amortecedor' }, r0));
            fab.objeto(Object.assign({ nome: 'Cabideiro basculante (mecanismo)', grupo: 'ferragem', mat: 'metal', x: vm.ir - 30, y: yInt + pd / 2 - 40, z: zCb - 250, dx: 30, dy: 80, dz: 300, obs: 'mecanismo lateral com amortecedor' }, r0));
            fab.objeto(Object.assign({ nome: 'Tubo cabideiro oval', grupo: 'ferragem', mat: 'metal', x: vm.il + 30, y: yInt + pd / 2 - 15, z: zCb, dx: vm.largInt - 60, dy: 30, dz: 15, obs: 'tubo do cabideiro basculante' }, r0));
            cont.cabBasc = (cont.cabBasc || 0) + 1;
            if (vm.largInt < 450 || vm.largInt > 1150) aviso(rot + ': cabideiro basculante pede vão de 45 a 115 cm (tem ' + fmtCm(vm.largInt) + ').', ref);
            if (z1 < 1700) dica(rot + ': cabideiro basculante serve para o alto do armário (acima de 1,70 m); aqui um cabideiro fixo resolve.', ref);
          } else if (m.tipo === 'tabua') {
            // tábua de passar retrátil: sai como gaveta e abre dobrada sobre a frente
            var lenTb = compCorredica(profUtil - yInt - folgaFundoC);
            if (!lenTb) { erro(rot + ': profundidade insuficiente para a tábua de passar retrátil.', ref); return; }
            var cjTb = fab.conjunto({ nome: 'Tábua de passar', tipo: 'corre', curso: Math.round(lenTb * 0.9), vao: vi, col: colIdx0, secao: j });
            fab.objeto(Object.assign({ nome: 'Tábua de passar retrátil (kit)', grupo: 'ferragem', mat: 'metal', x: vm.il + 37.5, y: yInt + 10, z: z0 + 15, dx: Math.min(vm.largInt - 75, 380), dy: lenTb, dz: Math.min(80, h - 20), conj: cjTb, obs: 'kit com corrediças; abre a ~85 cm do piso se possível' }, r0));
            cont.tabua = (cont.tabua || 0) + 1;
            if (vm.largInt < 400) erro(rot + ': tábua de passar retrátil pede pelo menos 40 cm de vão interno (tem ' + fmtCm(vm.largInt) + ').', ref);
            if (z0 < 650 || z0 > 1000) dica(rot + ': a tábua fica a ' + fmtCm(z0) + ' do piso; o confortável para passar é 80 a 90 cm.', ref);
          } else if (m.tipo === 'sapDesl') {
            // sapateira deslizante: bandejas com aba na frente, em corrediças, afastadas da dobradiça por calços
            var calS = 25, nsD = m.qtd || Math.max(1, Math.floor(h / REC_INTERNO.sapateira));
            var yS = yInt + 20, lenS = compCorredica(profUtil - yS - folgaFundoC);
            if (!lenS) { erro(rot + ': profundidade insuficiente para sapateira deslizante.', ref); return; }
            [vm.il, vm.ir - calS].forEach(function (xc0) {
              fab.chapa(Object.assign({ nome: 'Calço da sapateira', grupo: 'caixa', mat: matInt, eixoEsp: 'x', x: xc0, y: yS, z: z0, dx: calS, dy: profUtil - yS - 5, dz: h, veio: 'y', fitas: ['y'], obs: 'Afasta a sapateira da dobradiça' }, r0));
            });
            var pS = h / nsD;
            for (var qs = 0; qs < nsD; qs++) {
              var zb = z0 + qs * pS + 20;
              var cjS = fab.conjunto({ nome: 'Sapateira deslizante ' + (qs + 1), tipo: 'corre', curso: Math.round(lenS * 0.85), vao: vi, col: colIdx0, secao: j });
              var xb0 = vm.il + calS + 12.5, wb = vm.largInt - 2 * calS - 25;
              fab.chapa({ nome: 'Bandeja da sapateira', grupo: 'caixa', mat: matInt, eixoEsp: 'z', x: xb0, y: yS, z: zb, dx: wb, dy: lenS, dz: T, veio: 'x', fitas: ['x'], vao: vi, col: colIdx0, secao: j, conj: cjS, obs: 'Sapateira deslizante · corrediça telescópica ' + lenS + ' mm' });
              fab.chapa({ nome: 'Aba da sapateira', grupo: 'caixa', mat: matInt, eixoEsp: 'y', x: xb0, y: yS - T, z: zb, dx: wb, dy: T, dz: 50, veio: 'x', fitas: ['x'], vao: vi, col: colIdx0, secao: j, conj: cjS, obs: 'Aba de 5 cm: segura o calçado' });
              cont.sapDesl = (cont.sapDesl || 0) + 1;
            }
            if (pS < 150) aviso(rot + ': sapateira deslizante com ' + fmtCm(pS) + ' por nível. Por quê: abaixo de 15 cm só cabe rasteirinha.', ref);
          } else if (m.tipo === 'calceiro') {
            // calceiro deslizante: quadro aramado com barras, no alto do módulo, sai para a frente em corrediças
            var lenCc = compCorredica(profUtil - yInt - 20 - folgaFundoC);
            if (!lenCc) { erro(rot + ': profundidade insuficiente para o calceiro deslizante.', ref); return; }
            var cjCc = fab.conjunto({ nome: 'Calceiro', tipo: 'corre', curso: Math.round(lenCc * 0.8), vao: vi, col: colIdx0, secao: j });
            fab.objeto(Object.assign({ nome: 'Calceiro deslizante (aramado)', grupo: 'ferragem', mat: 'metal', x: vm.il + 37.5, y: yInt + 20, z: z1 - 110, dx: vm.largInt - 75, dy: lenCc, dz: 80, conj: cjCc,
              obs: 'calceiro com barras para ' + Math.max(6, Math.floor((lenCc - 40) / 45)) + ' calças · corrediças laterais' }, r0));
            cont.calceiros = (cont.calceiros || 0) + 1;
            if (h < 600) aviso(rot + ': calceiro com ' + fmtCm(h) + ' de altura livre. Por quê: a calça dobrada na barra pede 60 a 70 cm embaixo.', ref);
          } else if (m.tipo === 'cabideiro') {
            var zt = z1 - 60;
            tuboCabideiro(zt, 'Cabideiro ' + USOS_CABIDEIRO[m.uso].nome);
            cont.cabideiroMm += vm.largInt; cont.suportesCabideiro += 2;
            var rec = USOS_CABIDEIRO[m.uso].altura;
            if (h < rec - 80) aviso(rot + ': cabideiro ' + m.uso + ' com ' + fmtCm(h) + ' de altura livre (recomendado ' + fmtCm(rec) + '). Por quê: a roupa encosta embaixo e amassa.', ref);
            if (profUtil < 520) aviso(rot + ': profundidade útil de ' + fmtCm(profUtil) + ' é pouca para cabides (ideal ≥ 55 cm).', ref);
          } else if (m.tipo === 'gavetas') {
            // gavetas internas atrás das portas: calço de 25 mm de cada lado para passar da dobradiça e da porta aberta
            var calco = 25, nG2 = m.qtd || Math.max(1, Math.min(4, Math.floor(h / REC_INTERNO.gaveta)));
            var xi0 = vm.il + calco, xi1 = vm.ir - calco, yG = yInt + 20;
            fab.chapa(Object.assign({ nome: 'Calço da gaveta interna', grupo: 'caixa', mat: matInt, eixoEsp: 'x', x: vm.il, y: yG, z: z0, dx: calco, dy: profUtil - yG - 5, dz: h, veio: 'y', fitas: ['y'], obs: 'Afasta a gaveta da dobradiça (pode ser 2 chapas de 12,5)' }, r0));
            fab.chapa(Object.assign({ nome: 'Calço da gaveta interna', grupo: 'caixa', mat: matInt, eixoEsp: 'x', x: vm.ir - calco, y: yG, z: z0, dx: calco, dy: profUtil - yG - 5, dz: h, veio: 'y', fitas: ['y'], obs: 'Afasta a gaveta da dobradiça (pode ser 2 chapas de 12,5)' }, r0));
            // cada gaveta interna precisa de ~10,5 cm (caixa de 6 cm + frente + fresta): no vão baixo cabem menos
            var cabeG = Math.floor(h / 105);
            if (cabeG < 1) { erro(rot + ': vão de ' + fmtCm(h) + ' é baixo demais para gaveta interna (mínimo ~11 cm).', ref); return; }
            if (nG2 > cabeG) { aviso(rot + ': cabem ' + cabeG + ' gaveta(s) interna(s) neste vão (pediu ' + nG2 + ').', ref); nG2 = cabeG; }
            var fhI = h / nG2;
            var lenI2 = compCorredica(profUtil - yG - Tg - folgaFundoC);
            if (!lenI2) { erro(rot + ': profundidade insuficiente para gaveta interna.', ref); return; }
            for (var gk = 0; gk < nG2; gk++) {
              var zf0 = z0 + gk * fhI + 7.5, hfI = fhI - 15; // fresta de 15 mm entre elas: é o puxador (os dedos entram por baixo)
              var hbI = Math.max(60, hfI - 30);
              var cjI2 = fab.conjunto({ nome: 'Gaveta interna ' + (gk + 1), tipo: 'corre', curso: Math.round(lenI2 * 0.85), vao: vi, col: colIdx0, secao: j });
              var bx0I = xi0 + 12.5, bWI = xi1 - xi0 - 25, yBI = yG + Tg;
              fab.chapa({ nome: 'Frente gaveta interna', grupo: 'gaveta', mat: 'gaveta', eixoEsp: 'y', x: xi0 + 1, y: yG, z: zf0, dx: xi1 - xi0 - 2, dy: Tg, dz: hfI, veio: 'x', fitas: ['x', 'x', 'z', 'z'], vao: vi, col: colIdx0, secao: j, conj: cjI2, obs: 'Gaveta interna atrás da porta' });
              fab.chapa({ nome: 'Lateral gaveta', grupo: 'gaveta', mat: 'gaveta', eixoEsp: 'x', x: bx0I, y: yBI, z: zf0 + 10, dx: Tg, dy: lenI2, dz: hbI, veio: 'y', fitas: ['y'], vao: vi, col: colIdx0, secao: j, conj: cjI2 });
              fab.chapa({ nome: 'Lateral gaveta', grupo: 'gaveta', mat: 'gaveta', eixoEsp: 'x', x: bx0I + bWI - Tg, y: yBI, z: zf0 + 10, dx: Tg, dy: lenI2, dz: hbI, veio: 'y', fitas: ['y'], vao: vi, col: colIdx0, secao: j, conj: cjI2 });
              fab.chapa({ nome: 'Traseira gaveta', grupo: 'gaveta', mat: 'gaveta', eixoEsp: 'y', x: bx0I + Tg, y: yBI + lenI2 - Tg, z: zf0 + 10, dx: bWI - 2 * Tg, dy: Tg, dz: hbI, veio: 'x', fitas: ['x'], vao: vi, col: colIdx0, secao: j, conj: cjI2 });
              fab.chapa({ nome: 'Fundo gaveta', grupo: 'gaveta', mat: 'fundoGaveta', eixoEsp: 'z', x: bx0I + Tg - 8, y: yBI + Tg - 8, z: zf0 + 20, dx: bWI - 2 * Tg + 16, dy: lenI2 - 2 * Tg + 16, dz: Fg, fitas: [], vao: vi, col: colIdx0, secao: j, conj: cjI2, obs: 'Gaveta interna · rasgo 8 mm' });
              corredicasVisuais(xi0, xi1, zf0 + 10 + Math.max(4, (hbI - Math.min(45, hbI - 10)) / 2), yBI, lenI2, cjI2, r0, hbI - 10);
              cont.corredicas[lenI2] = (cont.corredicas[lenI2] || 0) + 1;
              cont.gavetas++;
            }
            if (fhI < 120) aviso(rot + ': gaveta interna com ' + fmtCm(fhI) + ' de altura. Por quê: abaixo de 12 cm não cabe nem roupa dobrada; use menos gavetas.', ref);
          }
        }

        // ------------------------------------------------ PORTAS
        if (cfg.tipo === 'portas' || cfg.tipo === 'coifa') {
          if (cfg.tipo === 'coifa') coifaEmbutida(); else interior();
          var portasLista = [], cantos = [];
          vm.colunas.forEach(function (cc, kc) {
            var cx0, cx1;
            if (embutida) { cx0 = kc === 0 ? reg.x0 : cc.x0 + g / 2; cx1 = kc === vm.colunas.length - 1 ? reg.x1 : cc.x1 - g / 2; }
            else { cx0 = kc === 0 ? reg.x0 : cc.x0 + g / 2; cx1 = kc === vm.colunas.length - 1 ? reg.x1 : cc.x1 - g / 2; }
            // canto cego (cozinha em L): a parte escondida atrás do outro balcão fica sem porta
            var colC = spec.colunas[cc.idx] || {};
            var cego = 0;
            if (colC.canto === 'esq' || colC.canto === 'dir') {
              cego = clamp(+colC.cego || (D + 20), 300, cx1 - cx0 - 250);
              var esp = 70; // espaçador: a porta do outro balcão (e o puxador) não bate nesta
              if (colC.canto === 'dir') { cx1 -= cego; } else { cx0 += cego; }
              // espaçador de frente, no plano das portas, colado logo depois da porta
              var xEsp = colC.canto === 'dir' ? cx1 + g : cx0 - g - esp;
              fab.chapa({ nome: 'Espaçador do canto', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: xEsp, y: reg.y0, z: reg.z0, dx: esp, dy: Tf, dz: regH, veio: 'z', fitas: ['z', 'z'], vao: vi, col: cc.idx, secao: j, obs: 'Canto cego · fixo · o balcão do outro lado encosta aqui' });
              cantos.push({ col: cc.idx, lado: colC.canto, cego: cego });
            }
            var cw = cx1 - cx0;
            // cada coluna decide as próprias portas (mesclar o interno não muda o externo)
            var cfgC = (spec.colunas[cc.idx] && spec.colunas[cc.idx].secoes[j]) || cfg;
            var nP = cego ? 1 : (cfgC.portas > 0 ? Math.min(2, cfgC.portas) : (cw > Math.min(spec.larguraMax, 600) + 1 ? 2 : 1));
            var pw = nP === 2 ? (cw - g) / 2 : cw;
            for (var k = 0; k < nP; k++) portasLista.push({ x: cx0 + k * (pw + g), w: pw, col: cc.idx, canto: cego ? colC.canto : null });
          });
          var nTot = portasLista.length;
          // ângulo da dobradiça: escolhido (110°, 155°, 170°) ou automático (155° quando há gaveta interna atrás)
          var temGavInt = Array.isArray(cfg.interno) && cfg.interno.some(function (m) { return m.tipo === 'gavetas'; });
          var angDob = [110, 155, 170].indexOf(+fr.anguloDobradica) >= 0 ? +fr.anguloDobradica : (temGavInt ? 155 : 110);
          if (temGavInt) info(rot + ': gavetas internas com calço de 25 mm de cada lado: passam pela porta aberta a 90° (portas que dividem a divisória abrem até 90° para não baterem uma na outra).', ref);
          cont.angulosDob = cont.angulosDob || {};
          var avisouDob = false; // conferência das dobradiças: um aviso por faixa, não um por porta
          portasLista.forEach(function (pp, k) {
            var lado;
            if (pp.canto) lado = pp.canto === 'dir' ? 'esq' : 'dir'; // dobradiça do lado oposto ao canto
            else if (nTot === 1) {
              lado = cfg.dobradica === 'dir' ? 'dir' : (cfg.dobradica === 'esq' ? 'esq' : (extDir && !extEsq ? 'dir' : 'esq'));
            } else if (nTot === 2) lado = k === 0 ? 'esq' : 'dir';
            else lado = (k % 2 === 0) ? 'esq' : 'dir';
            var interno = nTot > 2 && ((lado === 'esq' && k > 0) || (lado === 'dir' && k < nTot - 1));
            var th = tipoHinge(lado, false);
            var pesoP = pesoPorta(pp.w, regH, Tf, estilo) + (estilo === 'ripada' ? (pp.w * regH * ripa.espessura / 1e9) * 750 * ripa.largura / (ripa.largura + ripa.espaco) : 0);
            var nd = nDobradicas(regH, pp.w, pesoP);
            var ndRegra = dobradicasPelaRegra(regH, pp.w, pesoP);
            if (nd < ndRegra && !avisouDob) { avisouDob = true; aviso(rot + ': porta de ' + fmtCm(regH) + ' de altura com só ' + nd + ' dobradiça(s); a regra pede ' + ndRegra + '. Por quê: não cabem mais nessa altura sem uma encostar na outra. Confira se a porta não ficou baixa demais ou troque por gaveta.', ref); }
            if (!avisouDob && REGRAS.dobradicas.maximoPorPorta < pelaFaixa(REGRAS.dobradicas.quantidadePorAltura, regH)) { avisouDob = true; aviso(rot + ': porta de ' + fmtCm(regH) + ' de altura com ' + nd + ' dobradiças (máximo das suas regras). Por quê: porta alta com poucas dobradiças empena e cai com o tempo. Aumente o máximo por porta nas regras das ferragens.', ref); }
            if (pesoP > 16) aviso(rot + ': porta de ~' + Math.round(pesoP) + ' kg. Por quê: passa do que as dobradiças comuns seguram bem por muito tempo; use ' + nd + ' dobradiças, MDF mais leve ou divida em duas portas.', ref);
            cont.dobradicas[th] += nd; cont.portas++; puxadorConta();
            var pivX = lado === 'esq' ? pp.x : pp.x + pp.w;
            // Porta com a dobradiça numa divisória (a do vão vizinho gira no mesmo lugar): abre até 90°, quando as
            // duas ficam paralelas sem se tocar. Só a porta da ponta (dobradiça na lateral de fora) abre mais.
            var ponta = (lado === 'esq' && extEsq && pp.x <= reg.x0 + 1) || (lado === 'dir' && extDir && pp.x + pp.w >= reg.x1 - 1);
            var angPorta = ponta ? (pp.canto ? 165 : angDob) : 110;
            var abre = ponta ? (pp.canto ? 160 : { 110: 95, 155: 150, 170: 165 }[angPorta]) : 90;
            cont.angulosDob[angPorta] = (cont.angulosDob[angPorta] || 0) + nd;
            var cj = fab.conjunto({ nome: 'Porta', tipo: 'giro', eixo: 'z', pivot: { x: pivX, y: reg.y0, z: reg.z0 }, angulo: lado === 'esq' ? -abre : abre, vao: vi, col: pp.col, secao: j });
            var cfgPorta = (spec.colunas[pp.col] && spec.colunas[pp.col].secoes[j]) || cfg;
            usarEstilo(cfgPorta);
            matFrenteAtual = cfgPorta.frente2 && spec.materiais.frente2 ? 'frente2' : 'frente';
            var porta = frente({ nome: 'Porta', x: pp.x, y0: reg.y0, z: reg.z0, w: pp.w, h: regH, veio: veioF, vidroOk: true,
              vao: vi, col: pp.col, secao: j, conj: cj,
              obs: 'De abrir, dobradiça ' + nomeHinge[th] + ' à ' + (lado === 'esq' ? 'esquerda' : 'direita') + ' (' + nd + ' un)' + (vm.cuba ? ' · lado da cuba abaixo do fundo dela' : ''),
              meta: { tipo: 'porta', dobradica: lado, nDobradicas: nd, hinge: th } });
            aplicarPuxador(porta, { x: pp.x, z: reg.z0, w: pp.w, h: regH, y0: reg.y0, vidro: !porta && estilo === 'vidro', conj: cj, tipoFrente: 'porta', lado: lado, vao: vi, col: pp.col, secao: j });
            dobradicasVisuais(pp.x, pp.w, reg.z0, regH, lado, nd, cj, { vao: vi, col: pp.col, secao: j }, lado === 'esq' ? vm.il : vm.ir);
            if (cfgPorta.escamoteavel) {
              // porta escamoteável: abre a 90° e entra na lateral, correndo num trilho (precisa de vão lateral livre)
              var xT = lado === 'esq' ? vm.il : vm.ir - 30;
              fab.objeto({ nome: 'Trilho da porta escamoteável', grupo: 'ferragem', mat: 'metal', x: xT, y: yInt + 10, z: reg.z0 + 20, dx: 30, dy: Math.max(200, profUtil - yInt - 30), dz: 40, vao: vi, col: pp.col, secao: j, obs: 'em cima e embaixo; a porta recolhe na lateral' });
              fab.objeto({ nome: 'Trilho da porta escamoteável', grupo: 'ferragem', mat: 'metal', x: xT, y: yInt + 10, z: reg.z0 + regH - 60, dx: 30, dy: Math.max(200, profUtil - yInt - 30), dz: 40, vao: vi, col: pp.col, secao: j });
              porta && (porta.obs += ' · escamoteável (recolhe na lateral)');
              cont.escamoteaveis = (cont.escamoteaveis || 0) + 1;
              if (profUtil - yInt < pp.w + 50) aviso(rot + ': porta escamoteável de ' + fmtCm(pp.w) + ' precisa de ' + fmtCm(pp.w + 50) + ' de profundidade para recolher (tem ' + fmtCm(profUtil - yInt) + '). Use 2 folhas articuladas (sanfonada).', ref);
            }
            if (interno) erro(rot + ': sem divisória entre as portas, a ' + (k + 1) + 'ª porta não tem onde fixar a dobradiça. Por quê: a dobradiça precisa de uma lateral ou divisória. Use divisórias "cada par"/"cada porta" ou, ao mesclar o interno, deixe no máximo 2 portas no vão (uma abre para cada lado).', ref);
            if (pp.w > 600) aviso(rot + ': porta com ' + fmtCm(pp.w) + ' de largura passa do recomendado (até 60 cm). Por quê: o peso e a alavanca forçam as dobradiças, a porta cai com o tempo e abre muito sobre a circulação. Divida em duas portas ou aumente o número de colunas.', ref);
            if (regH > 2200) (regH > 2450 ? aviso : dica)(rot + ': porta com ' + fmtCm(regH) + ' de altura. Por quê: porta alta empena com a umidade e o próprio peso. Use ' + nd + ' dobradiças, endireitador de porta (ou puxador perfil, que trava) e, se possível, MDF de 25 mm.', ref);
            if (pp.w < 250) aviso(rot + ': porta com ' + fmtCm(pp.w) + ' de largura não é recomendada (mínimo 25 cm). Por quê: a dobradiça e o puxador quase se encontram, a porta abre pouco e o espaço interno fica difícil de usar. Use nicho, porta-temperos ou junte com a coluna ao lado.', ref);
          });
          cantos.forEach(function (ct) {
            R.elementos.push({ tipo: 'canto', nome: 'Canto cego', col: ct.col, texto: 'Canto cego de ' + fmtCm(ct.cego) + ' à ' + (ct.lado === 'dir' ? 'direita' : 'esquerda') + ' (fica atrás do balcão do outro lado); porta com dobradiça de 165° e espaçador de 70 mm.' });
            info('Coluna ' + (ct.col + 1) + ': canto cego de ' + fmtCm(ct.cego) + ' — use dobradiça de 165° na porta e, se quiser aproveitar o fundo, um aramado de canto (canto mágico ou bandejas giratórias).');
          });
          if (vm.cuba && nTot) info(rot + ': portas sob a cuba — as dobradiças do lado da cuba ficam abaixo do fundo dela (2 cm de folga); redistribua na altura se o sifão invadir.', ref);
        }

        // ------------------------------------------------ BASCULANTE
        else if (cfg.tipo === 'basculante') {
          interior();
          var thB = tipoHinge('topo');
          var ndB = nDobradicasBasculante(regW);
          cont.dobradicas[thB] += ndB; cont.basculantes++; cont.pistoes += regW > 600 ? 2 : 1; puxadorConta();
          var cjB = fab.conjunto({ nome: 'Basculante', tipo: 'giro', eixo: 'x', pivot: { x: reg.x0, y: reg.y0, z: reg.z1 }, angulo: -100, vao: vi, col: colIdx0, secao: j });
          var pb = frente({ nome: 'Porta basculante', x: reg.x0, y0: reg.y0, z: reg.z0, w: regW, h: regH, veio: veioF, vidroOk: true,
            vao: vi, col: colIdx0, secao: j, conj: cjB, obs: 'Abre para cima · ' + ndB + ' dobradiças ' + nomeHinge[thB] + ' + pistão a gás',
            meta: { tipo: 'basculante', dobradica: 'topo', nDobradicas: ndB, hinge: thB } });
          aplicarPuxador(pb, { x: reg.x0, z: reg.z0, w: regW, h: regH, y0: reg.y0, vidro: !pb && estilo === 'vidro', conj: cjB, tipoFrente: 'basculante', vao: vi, col: colIdx0, secao: j });
          dobradicasTopo(reg.x0, regW, reg.z0 + regH, ndB, cjB, { vao: vi, col: colIdx0, secao: j }, sm.it);
          if (regH > 500) aviso(rot + ': basculante com ' + fmtCm(regH) + ' de altura passa do recomendado (até 50 cm). Por quê: o pistão tem de vencer o peso da porta, que abre para cima e pode bater na cabeça. Use articulador (tipo Aventos) ou portas de giro.', ref);
          if (regW > 1000) aviso(rot + ': basculante com ' + fmtCm(regW) + ' de largura passa do recomendado (até 1 m). Por quê: a porta torce na abertura e um pistão de cada lado não segura. Use pistões reforçados ou divida em dois basculantes.', ref);
        }

        // ------------------------------------------------ TULHA (roupa suja): a frente tomba para fora, girando embaixo, com o cesto junto
        else if (cfg.tipo === 'tulha') {
          var angT = 32;
          var cjT = fab.conjunto({ nome: 'Tulha', tipo: 'giro', eixo: 'x', pivot: { x: reg.x0, y: reg.y0, z: reg.z0 }, angulo: angT, vao: vi, col: colIdx0, secao: j });
          var ft = frente({ nome: 'Frente tulha', x: reg.x0, y0: reg.y0, z: reg.z0, w: regW, h: regH, veio: veioF,
            vao: vi, col: colIdx0, secao: j, conj: cjT, obs: 'Tomba para fora (' + angT + '°) · dobradiças na base + braço limitador',
            meta: { tipo: 'tulha' } });
          aplicarPuxador(ft, { x: reg.x0, z: reg.z0, w: regW, h: regH, y0: reg.y0, conj: cjT, tipoFrente: 'basculante', vao: vi, col: colIdx0, secao: j });
          // cesto aramado preso na frente (gira junto): mais fundo embaixo, como uma cunha
          var cw2 = Math.max(150, vm.largInt - 40), ch2 = Math.max(150, sm.altInt - 80), cd2 = Math.min(320, profUtil - 60);
          fab.objeto({ nome: 'Cesto da tulha (aramado)', grupo: 'ferragem', mat: 'metal', x: vm.il + 20, y: yInt + 10, z: sm.ib + 30, dx: cw2, dy: cd2, dz: ch2, vao: vi, col: colIdx0, secao: j, conj: cjT,
            forma: { plano: 'yz', pts: [[0, 0], [cd2, 0], [cd2 * 0.35, ch2], [0, ch2]] }, obs: 'cesto de roupa suja ' + Math.round(cw2) + ' × ' + Math.round(ch2) + ' mm' });
          cont.tulhas = (cont.tulhas || 0) + 1;
          if (sm.altInt < 450) aviso(rot + ': tulha com ' + fmtCm(sm.altInt) + ' de altura interna. Por quê: abaixo de 45 cm o cesto fica raso e a roupa transborda ao tombar. Use a faixa mais alta da coluna.', ref);
        }

        // ------------------------------------------------ PORTA-TOALHAS: frente estreita que corre com 2 ou 3 varões
        else if (cfg.tipo === 'toalhas') {
          var lenTo = compCorredica(profUtil - yInt - folgaFundoC);
          if (!lenTo) { erro(rot + ': profundidade insuficiente para o porta-toalhas deslizante.', ref); return; }
          var cjTo = fab.conjunto({ nome: 'Porta-toalhas', tipo: 'corre', curso: Math.round(lenTo * 0.85), vao: vi, col: colIdx0, secao: j });
          var fto = frente({ nome: 'Frente porta-toalhas', x: reg.x0, y0: reg.y0, z: reg.z0, w: regW, h: regH, veio: veioF, vao: vi, col: colIdx0, secao: j, conj: cjTo, obs: 'Porta-toalhas de correr', meta: { tipo: 'temperos' } });
          aplicarPuxador(fto, { x: reg.x0, z: reg.z0, w: regW, h: regH, y0: reg.y0, conj: cjTo, tipoFrente: 'gaveta', vao: vi, col: colIdx0, secao: j });
          fab.objeto({ nome: 'Corrediça do porta-toalhas (superior)', grupo: 'ferragem', mat: 'metal', x: (vm.il + vm.ir) / 2 - 15, y: yInt, z: sm.it - 50, dx: 30, dy: lenTo, dz: 35, conj: cjTo, vao: vi, col: colIdx0, secao: j });
          var nVt = vm.largInt >= 150 ? 3 : 2;
          for (var tv = 0; tv < nVt; tv++) fab.objeto({ nome: 'Varão do porta-toalhas', grupo: 'ferragem', mat: 'metal', x: vm.il + (vm.largInt) * (tv + 1) / (nVt + 1) - 6, y: yInt + 20, z: sm.it - 90, dx: 12, dy: lenTo - 40, dz: 12, conj: cjTo, vao: vi, col: colIdx0, secao: j });
          cont.toalhas = (cont.toalhas || 0) + 1;
          if (vm.largInt < 100 || vm.largInt > 300) aviso(rot + ': porta-toalhas pede 10 a 30 cm de vão (tem ' + fmtCm(vm.largInt) + ').', ref);
        }

        // ------------------------------------------------ PORTAS DE CORRER
        // Folhas sobrepostas em dois planos, correndo num trilho superior (roldanas) com guia embaixo.
        // As folhas da frente correm por cima das de trás; transpasse de 30 mm entre elas.
        else if (cfg.tipo === 'correr') {
          interior();
          // colunas vizinhas com portas de correr na mesma faixa formam um só conjunto: as folhas
          // atravessam as divisórias (que ficam atrás, segurando as prateleiras)
          var correrEm = function (v) { return v && v.secoes.filter(function (s2) { return s2.cfg.tipo === 'correr' && Math.abs(s2.z0 - sm.z0) < 1 && Math.abs(s2.z1 - sm.z1) < 1; })[0]; };
          if (correrEm(vaosM[vi - 1])) return; // as folhas já foram desenhadas a partir do primeiro vão do conjunto
          var ultimo = vm;
          while (correrEm(vaosM[ultimo.idx + 1])) ultimo = vaosM[ultimo.idx + 1];
          var extDirC = ultimo.idx === nV - 1;
          var rc = { x0: vm.x0 + (extEsq ? (cantosArred ? raioC + g / 2 : 0) : g / 2), x1: ultimo.x1 - (extDirC ? (cantosArred ? raioC + g / 2 : 0) : g / 2), z0: sm.z0 + (extBaixo ? 0 : g / 2), z1: sm.z1 - (extTopo ? folgaTopoF : g / 2) };
          var trans = 30, tSup = 18, tInf = 10, folgaPl = 6;
          var wC = rc.x1 - rc.x0, hF = rc.z1 - rc.z0 - tSup - tInf - 4;
          // folhas: escolhidas (2, 3 ou 4) ou automáticas, para cada folha ficar com até ~1 m
          var nF = [2, 3, 4].indexOf(+cfg.folhas) >= 0 ? +cfg.folhas : (wC <= 1900 ? 2 : (wC <= 2800 ? 3 : 4));
          var fw = (wC + (nF - 1) * trans) / nF;
          var yA = -Tf, yB = -2 * Tf - folgaPl, yTr = yB; // planos: de trás (A) e da frente (B)
          var bibK = spec.leve ? null : bibPerfil(bibOk(cfg.bibCorrer), 'Trilho');
          // trilho superior (duplo) e guia inferior, na largura toda
          fab.objeto({ nome: bibK ? 'Trilho ' + bibK.nome : 'Trilho superior duplo (porta de correr)', grupo: 'ferragem', mat: 'metal', x: rc.x0, y: yTr, z: rc.z1 - tSup, dx: wC, dy: -yTr, dz: tSup, vao: vi, col: colIdx0, secao: j,
            forma: bibK ? null : { plano: 'yz', pts: [[0, 0], [2, 0], [2, tSup - 2], [Tf + folgaPl / 2 - 1, tSup - 2], [Tf + folgaPl / 2 - 1, 0], [Tf + folgaPl / 2 + 1, 0], [Tf + folgaPl / 2 + 1, tSup - 2], [-yTr - 2, tSup - 2], [-yTr - 2, 0], [-yTr, 0], [-yTr, tSup], [0, tSup]] },
            biblio: bibK ? bibDe(bibK, { encaixe: 'esticar', longo: 'x', apoiar: 'z' }) : null });
          fab.objeto({ nome: 'Guia inferior (porta de correr)', grupo: 'ferragem', mat: 'metal', x: rc.x0, y: yTr, z: rc.z0, dx: wC, dy: -yTr, dz: tInf, vao: vi, col: colIdx0, secao: j,
            forma: { plano: 'yz', pts: [[0, 0], [-yTr, 0], [-yTr, tInf], [-yTr - 2, tInf], [-yTr - 2, 2], [Tf + folgaPl / 2 + 1, 2], [Tf + folgaPl / 2 + 1, tInf], [Tf + folgaPl / 2 - 1, tInf], [Tf + folgaPl / 2 - 1, 2], [2, 2], [2, tInf], [0, tInf]] } });
          for (var kf = 0; kf < nF; kf++) {
            var frenteDaFrente = kf % 2 === 1;
            var xf = rc.x0 + kf * (fw - trans);
            var cjF = frenteDaFrente ? fab.conjunto({ nome: 'Porta de correr ' + (kf + 1), tipo: 'corre', eixo: 'x', curso: -Math.round(fw - trans), vao: vi, col: colIdx0, secao: j }) : null;
            var yF = frenteDaFrente ? yB : yA, zF = rc.z0 + tInf + 2;
            var metaF = { tipo: 'correr', folha: kf + 1, folhas: nF, plano: frenteDaFrente ? 'frente' : 'tras' };
            var obsF = 'Correr · ' + nF + ' folhas · transpasse ' + trans + ' mm · roldanas no trilho superior';
            var rF = { vao: vi, col: colIdx0, secao: j, conj: cjF };
            // acabamento de cada folha: MDF, vidro (com o tipo), reflecta ou espelho em quadro de alumínio, ou palhinha
            var cfgF = (cfg.folhasCfg || [])[kf] || {};
            var acab = cfgF.acab || cfg.acabCorrer || 'mdf';
            var folha = null;
            if (acab === 'vidro' || acab === 'reflecta' || acab === 'espelho') {
              var pq = 25, tipoV = acab === 'vidro' ? (VIDROS[cfgF.vidro || cfg.vidroCorrer] ? (cfgF.vidro || cfg.vidroCorrer) : 'incolor') : acab;
              [[xf, zF, pq, hF], [xf + fw - pq, zF, pq, hF], [xf + pq, zF, fw - 2 * pq, pq], [xf + pq, zF + hF - pq, fw - 2 * pq, pq]].forEach(function (q) {
                fab.objeto(Object.assign({ nome: 'Quadro de alumínio da folha', grupo: 'frente', mat: 'metal', x: q[0], y: yF, z: q[1], dx: q[2], dy: Tf, dz: q[3] }, rF));
              });
              folha = fab.objeto(Object.assign({ nome: VIDROS[tipoV].nome + ' (folha de correr)', grupo: 'frente', mat: 'vidro_' + tipoV, x: xf + pq, y: yF + Tf / 2 - 2, z: zF + pq, dx: fw - 2 * pq, dy: 4, dz: hF - 2 * pq, obs: obsF, meta: metaF }, rF));
              cont.vidrosCorrer = cont.vidrosCorrer || {};
              cont.vidrosCorrer[VIDROS[tipoV].nome] = (cont.vidrosCorrer[VIDROS[tipoV].nome] || 0) + (fw - 2 * pq) * (hF - 2 * pq) / 1e6;
              cont.perfilCorrerMm = (cont.perfilCorrerMm || 0) + 2 * (fw + hF);
            } else if (acab === 'palhinha' && fw >= 240) {
              var qm2 = 70;
              folha = fab.chapa(Object.assign({ nome: 'Folha de correr · montante', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: xf, y: yF, z: zF, dx: qm2, dy: Tf, dz: hF, veio: 'z', fitas: ['z', 'z', 'x', 'x'], obs: 'quadro p/ tela', meta: metaF }, rF));
              fab.chapa(Object.assign({ nome: 'Folha de correr · montante', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: xf + fw - qm2, y: yF, z: zF, dx: qm2, dy: Tf, dz: hF, veio: 'z', fitas: ['z', 'z', 'x', 'x'], obs: 'quadro p/ tela' }, rF));
              fab.chapa(Object.assign({ nome: 'Folha de correr · travessa', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: xf + qm2, y: yF, z: zF, dx: fw - 2 * qm2, dy: Tf, dz: qm2, veio: 'x', fitas: ['x'] }, rF));
              fab.chapa(Object.assign({ nome: 'Folha de correr · travessa', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: xf + qm2, y: yF, z: zF + hF - qm2, dx: fw - 2 * qm2, dy: Tf, dz: qm2, veio: 'x', fitas: ['x'] }, rF));
              fab.objeto(Object.assign({ nome: 'Tela ' + telaInfo.nome.toLowerCase(), grupo: 'frente', mat: 'tela', x: xf + qm2, y: yF + Tf / 2 - 1.5, z: zF + qm2, dx: fw - 2 * qm2, dy: 3, dz: hF - 2 * qm2 }, rF));
              cont.telaM2 = (cont.telaM2 || 0) + (fw - 2 * qm2 + 16) * (hF - 2 * qm2 + 16) / 1e6;
            } else {
              folha = fab.chapa(Object.assign({ nome: 'Folha de correr', grupo: 'frente', mat: matFrenteAtual, eixoEsp: 'y', x: xf, y: yF, z: zF, dx: fw, dy: Tf, dz: hF, veio: veioF, fitas: ['x', 'x', 'z', 'z'], obs: obsF, meta: metaF }, rF));
            }
            // puxador da folha, na borda que fica livre: concha embutida, perfil vertical, cava vertical ou nenhum
            var puxC = cfg.puxCorrer || 'concha';
            var bordaLivreDir = kf === 0; // a primeira folha puxa pela direita; as outras, pela esquerda
            if (puxC === 'concha') {
              var xc = bordaLivreDir ? xf + fw - trans - 50 : xf + 30;
              fab.objeto(Object.assign({ nome: 'Puxador concha', grupo: 'ferragem', mat: 'metal', x: xc, y: yF - 1, z: zF + hF / 2 - 60, dx: 20, dy: 6, dz: 120 }, rF));
            } else if (puxC === 'perfil' && acab === 'mdf') {
              var xpv = bordaLivreDir ? xf + fw - trans - 22 : xf;
              fab.objeto(Object.assign({ nome: 'Perfil puxador vertical', grupo: 'ferragem', mat: 'metal', x: xpv, y: yF, z: zF, dx: 22, dy: Tf, dz: hF, obs: 'Embutido na borda da folha (não raspa na outra folha)' }, rF));
              cont.puxadorPerfilMm += hF;
            } else if (puxC === 'cava' && acab === 'mdf') {
              var xcv = bordaLivreDir ? xf + fw - trans - 18 : xf + 2;
              fab.objeto(Object.assign({ nome: 'Cava vertical usinada', grupo: 'ferragem', mat: 'plastico', x: xcv, y: yF - 0.5, z: zF + hF * 0.3, dx: 16, dy: 1, dz: hF * 0.4, obs: 'Cava usinada na face, 16 mm' }, rF));
            }
            cont.portasCorrer = (cont.portasCorrer || 0) + 1; cont.portas++;
            if (!folha && estilo !== 'vidro' && estilo !== 'palhinha') aviso(rot + ': folha de correr não desenhada.', ref);
          }
          cont.trilhoCorrerMm = (cont.trilhoCorrerMm || 0) + wC;
          cont.kitsCorrer = (cont.kitsCorrer || []).concat([{ folhas: nF, larg: wC, bib: bibK }]);
          R.elementos.push({ tipo: 'correr', nome: 'Portas de correr', col: colIdx0, frenteW: wC, frenteH: hF, folhas: nF,
            texto: nF + ' folhas de ' + fmtCm(fw) + ' × ' + fmtCm(hF) + ', transpasse de ' + trans + ' mm, trilho superior duplo com roldanas e guia inferior' + (bibK ? ' (' + bibK.nome + ')' : '') + '.' });
          if (fw > 1000) aviso(rot + ': folha de correr com ' + fmtCm(fw) + ' de largura passa do recomendado (até 1 m). Por quê: a folha larga pesa nas roldanas e empena; use 3 folhas.', ref);
          if (hF > 2400) aviso(rot + ': folha de correr com ' + fmtCm(hF) + ' de altura passa do recomendado (até 2,40 m). Por quê: empena com a umidade e sai do trilho; use MDF 25 mm ou perfil de alumínio.', ref);
          if (wC < 800) aviso(rot + ': portas de correr num vão de ' + fmtCm(wC) + '. Por quê: abaixo de ~80 cm cada folha abre menos de 40 cm e quase não dá para usar; prefira portas de giro.', ref);
          if (Array.isArray(cfg.interno) && cfg.interno.some(function (m) { return m.tipo === 'gavetas'; })) info(rot + ': gavetas internas atrás de porta de correr abrem com a folha corrida para o lado; deixe as gavetas no vão que fica livre quando a folha da frente corre.', ref);
          if (D < 450 && !cont.avisoCorrerProf) { cont.avisoCorrerProf = true; info('Portas de correr ficam ' + (2 * Tf + folgaPl) + ' mm à frente da caixa (dois planos de folha): considere isso na circulação.'); }
        }

        // ------------------------------------------------ GAVETAS
        else if (cfg.tipo === 'gavetas') {
          var itens = cfg.itens;
          var nG = itens.length;
          var pesos = itens.map(function (it) { return it.tipo === 'gaveta' ? 1 : 2; });
          var fixoH = 0, pesoAuto = 0;
          itens.forEach(function (it, k) { if (isNum(it.altura) && it.altura > 0) fixoH += it.altura; else pesoAuto += pesos[k]; });
          var livre = regH - (nG - 1) * g - fixoH;
          var hs = itens.map(function (it, k) { return isNum(it.altura) && it.altura > 0 ? it.altura : (pesoAuto ? livre * pesos[k] / pesoAuto : 0); });
          if (pesoAuto === 0 && Math.abs(livre) > 1) { hs[nG - 1] += livre; }
          var oculta = spec.gavetas.corredica === 'oculta';
          // folga de cada lado entre a lateral do móvel e a da gaveta: a do modelo de corrediça escolhido
          // (ficha da biblioteca) ou a padrão (telescópica 12,5 mm; oculta 5 mm)
          var clear = bibCorr && +bibCorr.folga > 0 ? +bibCorr.folga : (oculta ? 5 : 12.5);
          var yBox = yInt;
          var lenC = compCorredica(profUtil - yBox - folgaFundoC);
          if (!lenC) erro(rot + ': profundidade útil (' + fmtMm(profUtil - yBox) + ') não comporta corrediça (a menor da tabela tem ' + REGRAS.corredicas.comprimentos[0] + ' mm, mais ' + folgaFundoC + ' mm de folga no fundo). Por quê: a gaveta não abre nem fecha direito. Aumente a profundidade ou use porta.', ref);
          var bx0 = vm.il + clear, bx1 = vm.ir - clear, bW = bx1 - bx0;
          // gaveta inviável: o projeto "fecha", mas por dentro não cabe nada (dica de marcenaria)
          if (bW - 2 * Tg < 200) erro(rot + ': a caixa da gaveta fica com só ' + fmtCm(Math.max(0, bW - 2 * Tg)) + ' de largura útil por dentro. Por quê: no projeto parece viável, mas na obra a gaveta fica minúscula e não serve para o cliente. Use porta-temperos, nicho ou junte com a coluna ao lado (mínimo 20 cm úteis).', ref);
          else if (vm.largInt < 300) aviso(rot + ': gaveta com ' + fmtCm(vm.largInt) + ' de vão interno não é recomendada (mínimo 30 cm). Por quê: a corrediça ocupa 2,5 cm e as laterais da caixa mais 3 cm, sobrando só ' + fmtCm(Math.max(0, vm.largInt - 25 - 2 * Tg)) + ' por dentro: não cabe talher nem utensílio e a gaveta fica instável. Para vãos de 15 a 30 cm use porta-temperos (aramado de correr) ou nicho.', ref);
          if (vm.largInt > 900) aviso(rot + ': gaveta com ' + fmtCm(vm.largInt) + ' de vão interno passa do recomendado (até 90 cm). Por quê: o fundo de 6 mm enverga com o peso e as corrediças comuns (até 35 kg) ficam no limite. Use fundo de 15 mm, corrediça reforçada (45 kg ou mais) ou divida em duas colunas.', ref);
          if (vm.cuba) aviso(rot + ': gavetas no módulo da cuba precisam de recorte em "U" para o sifão — confirme com o marceneiro.', ref);
          var zf = reg.z0, fz = [];
          for (var q = 0; q < nG; q++) { fz.push([zf, zf + hs[q]]); zf += hs[q] + g; }
          for (var k3 = 0; k3 < nG; k3++) {
            var it3 = itens[k3];
            var f0 = fz[k3][0], f1 = fz[k3][1], fh = f1 - f0;
            seqGav++;
            var nomeG = (it3.tipo === 'gaveta' ? 'Gaveta' : 'Gavetão') + ' ' + seqGav;
            cont.gavetas++; puxadorConta();
            var cjG = fab.conjunto({ nome: nomeG, tipo: 'corre', curso: Math.round(lenC * 0.85), vao: vi, col: colIdx0, secao: j });
            var fg = frente({ nome: 'Frente gaveta', x: reg.x0, y0: reg.y0, z: f0, w: regW, h: fh, veio: veioF,
              vao: vi, col: colIdx0, secao: j, conj: cjG, obs: nomeG + (it3.uso && USOS_GAVETA[it3.uso] ? ' · ' + USOS_GAVETA[it3.uso].nome.split(' · ')[0] : ''),
              meta: { tipo: 'gaveta', ordem: k3, item: it3.tipo } });
            aplicarPuxador(fg, { x: reg.x0, z: f0, w: regW, h: fh, y0: reg.y0, conj: cjG, tipoFrente: 'gaveta', vao: vi, col: colIdx0, secao: j });
            if (fh < 100) aviso(rot + ': frente de gaveta com ' + fmtCm(fh) + ' de altura não é recomendada (mínimo 10 cm). Por quê: sobra pouca caixa por dentro e não há altura para o puxador.', ref);
            if (k3 > 0 && pux.tipo === 'cava') {
              fab.chapa({ nome: 'Travessa entre gavetas', grupo: 'caixa', mat: matInt, eixoEsp: 'y', x: vm.il, y: yInt + 2, z: f0 - g / 2 - 20, dx: vm.largInt, dy: T, dz: 40, veio: 'x', fitas: [], vao: vi, col: colIdx0, secao: j });
              cont.travessasCava++;
            }
            if (!lenC) continue;
            cont.corredicas[lenC] = (cont.corredicas[lenC] || 0) + 1;
            var cavaTrav = pux.tipo === 'cava';
            var zBox = Math.max(f0 + (cavaTrav && k3 > 0 ? (oculta ? 32 : 21) : 20), sm.ib + 12);
            var lim = k3 === nG - 1 ? itCorre - folgaTopoCorre : fz[k3 + 1][0] - (cavaTrav ? 25 : -8);
            var hb = Math.min(fh - 40, lim - zBox);
            if (hb < 70) { erro(rot + ': ' + nomeG.toLowerCase() + ' com caixa de só ' + fmtMm(hb) + ' de altura útil. Por quê: no projeto parece viável, mas abaixo de 7 cm não cabe talher deitado nem pano de prato e a gaveta fica sem uso. Aumente a frente ou use menos gavetas na coluna.', ref); hb = Math.max(hb, 40); }
            var obsG = nomeG + (vm.cuba ? ' · recorte p/ sifão' : '');
            var hI = 80, temInterna = it3.tipo === 'interna' && hb - hI - 25 >= 100;
            if (it3.tipo === 'interna' && !temInterna) aviso(rot + ': o gavetão não tem altura para gaveta interna (precisa de ~' + fmtCm(hI + 25 + 100 + 40) + ' de frente).', ref);
            var hbG = temInterna ? hb - hI - 25 : hb; // caixa do gavetão fica abaixo da interna
            fab.chapa({ nome: 'Lateral gaveta', grupo: 'gaveta', mat: 'gaveta', eixoEsp: 'x', x: bx0, y: yBox, z: zBox, dx: Tg, dy: lenC, dz: hbG, veio: 'y', fitas: ['y'], vao: vi, col: colIdx0, secao: j, conj: cjG, obs: obsG });
            fab.chapa({ nome: 'Lateral gaveta', grupo: 'gaveta', mat: 'gaveta', eixoEsp: 'x', x: bx1 - Tg, y: yBox, z: zBox, dx: Tg, dy: lenC, dz: hbG, veio: 'y', fitas: ['y'], vao: vi, col: colIdx0, secao: j, conj: cjG, obs: obsG });
            fab.chapa({ nome: 'Contrafrente', grupo: 'gaveta', mat: 'gaveta', eixoEsp: 'y', x: bx0 + Tg, y: yBox, z: zBox, dx: bW - 2 * Tg, dy: Tg, dz: hbG, veio: 'x', fitas: ['x'], vao: vi, col: colIdx0, secao: j, conj: cjG, obs: obsG });
            fab.chapa({ nome: 'Traseira gaveta', grupo: 'gaveta', mat: 'gaveta', eixoEsp: 'y', x: bx0 + Tg, y: yBox + lenC - Tg, z: zBox, dx: bW - 2 * Tg, dy: Tg, dz: hbG, veio: 'x', fitas: ['x'], vao: vi, col: colIdx0, secao: j, conj: cjG, obs: obsG });
            fab.chapa({ nome: 'Fundo gaveta', grupo: 'gaveta', mat: 'fundoGaveta', eixoEsp: 'z', x: bx0 + Tg - 8, y: yBox + Tg - 8, z: zBox + 10, dx: bW - 2 * Tg + 16, dy: lenC - 2 * Tg + 16, dz: bW >= 700 ? Math.max(Fg, 9) : Fg, fitas: [], vao: vi, col: colIdx0, secao: j, conj: cjG, obs: nomeG + ' · rasgo 8 mm' + (bW >= 700 && Fg < 9 ? ' · fundo de 9 mm (gaveta com 70 cm ou mais não empena)' : '') });
            if (bW >= 700 && Fg < 9) cont.fundo9 = (cont.fundo9 || 0) + 1;
            if (it3.org === 'talheres' || it3.org === 'grade' || it3.org === 'joias') {
              // divisórias de MDF 10 mm encaixadas (meia-madeira no cruzamento), na altura da caixa até 8 cm
              var dIx0 = bx0 + Tg, dIx1 = bx0 + bW - Tg, dIy0 = yBox + Tg, dIy1 = yBox + lenC - Tg, dZ = zBox + 10 + Fg, dH = Math.min(it3.org === 'joias' ? 45 : 80, hbG - 30), eD = it3.org === 'joias' ? 6 : 10;
              var nL = it3.org === 'talheres' ? 4 : (it3.org === 'joias' ? 5 : 3); // compartimentos no sentido da largura
              for (var dl = 1; dl < nL; dl++) fab.chapa({ nome: 'Divisória da gaveta', grupo: 'gaveta', mat: 'gaveta', eixoEsp: 'x', x: dIx0 + (dIx1 - dIx0) * dl / nL - eD / 2, y: dIy0, z: dZ, dx: eD, dy: dIy1 - dIy0, dz: dH, veio: 'y', fitas: ['y'], vao: vi, col: colIdx0, secao: j, conj: cjG, obs: 'Organizador ' + it3.org });
              if (it3.org === 'joias') for (var dj = 1; dj < 4; dj++) fab.chapa({ nome: 'Divisória da gaveta', grupo: 'gaveta', mat: 'gaveta', eixoEsp: 'y', x: dIx0, y: dIy0 + (dIy1 - dIy0) * dj / 4 - eD / 2, z: dZ, dx: dIx1 - dIx0, dy: eD, dz: dH, veio: 'x', fitas: ['x'], vao: vi, col: colIdx0, secao: j, conj: cjG, obs: 'Divisória de joias (forrar com veludo)' });
              if (it3.org === 'grade') for (var dc = 1; dc < 3; dc++) fab.chapa({ nome: 'Divisória da gaveta', grupo: 'gaveta', mat: 'gaveta', eixoEsp: 'y', x: dIx0, y: dIy0 + (dIy1 - dIy0) * dc / 3 - eD / 2, z: dZ, dx: dIx1 - dIx0, dy: eD, dz: dH, veio: 'x', fitas: ['x'], vao: vi, col: colIdx0, secao: j, conj: cjG, obs: 'Organizador grade · meia-madeira' });
              if (dH < 40) aviso(rot + ': divisória da gaveta com só ' + fmtCm(dH) + ' de altura (caixa baixa).', ref);
            }
            if (oculta && bibCorr) {
              var meioO = fab.conjunto({ nome: 'Corrediça (trilho intermediário)', tipo: 'corre', curso: -Math.round(lenC * 0.85 / 2), pai: cjG, segue: true, vao: vi, col: colIdx0, secao: j });
              [[vm.il, 1], [vm.ir, -1]].forEach(function (ld) {
                var lwB = clear + Tg;
                fab.objeto({ nome: 'Corrediça ' + bibCorr.nome, grupo: 'ferragem', mat: 'metal', x: ld[1] > 0 ? ld[0] : ld[0] - lwB, y: yBox, z: zBox - 12.5, dx: lwB, dy: lenC, dz: 12, vao: vi, col: colIdx0, secao: j,
                  biblio: bibDe(bibCorr, { encaixe: 'esticar', longo: 'y', virar: ld[1] > 0 ? !!bibCorr.virar : !bibCorr.virar,
                    mover: { tipo: 'trilho', eixo: 'x', parede: ld[1] > 0 ? 'min' : 'max', movel: cjG, meio: meioO } }) });
              });
            } else if (oculta) {
              // corrediça oculta (tipo Tandem): trilho fixo em "L" na lateral do móvel e trilho móvel em "U"
              // sob a lateral da gaveta (folga de 5 mm de cada lado)
              [[vm.il, 1], [vm.ir, -1]].forEach(function (ld) {
                var lw = clear + Tg, sgo = ld[1];
                var xF = sgo > 0 ? ld[0] : ld[0] - lw;
                var ptsL = [[0, 0], [lw, 0], [lw, 1.5], [1.5, 1.5], [1.5, 12], [0, 12]];
                if (sgo < 0) ptsL = ptsL.map(function (q) { return [r1(lw - q[0]), q[1]]; });
                fab.objeto({ nome: 'Corrediça oculta (trilho fixo)', grupo: 'ferragem', mat: 'metal', x: xF, y: yBox, z: zBox - 12.5, dx: lw, dy: lenC, dz: 12, vao: vi, col: colIdx0, secao: j, forma: { plano: 'xz', pts: ptsL } });
                var xM = sgo > 0 ? ld[0] + clear : ld[0] - clear - Tg;
                fab.objeto({ nome: 'Corrediça oculta (trilho móvel)', grupo: 'ferragem', mat: 'metal', x: xM, y: yBox, z: zBox - 10.5, dx: Tg, dy: lenC, dz: 10, conj: cjG, vao: vi, col: colIdx0, secao: j,
                  forma: { plano: 'xz', pts: [[0, 0], [Tg, 0], [Tg, 10], [r1(Tg - 1.2), 10], [r1(Tg - 1.2), 1.2], [1.2, 1.2], [1.2, 10], [0, 10]] } });
              });
            } else corredicasVisuais(vm.il, vm.ir, zBox + Math.max(4, (hbG - Math.min(45, hbG - 10)) / 2), yBox, lenC, cjG, refs, hbG - 10);

            if (temInterna) {
              // gaveta interna oculta: presa nas laterais do móvel, acima da caixa do gavetão e atrás da frente dele.
              // Só abre com o gavetão aberto e para 20 mm antes da frente do gavetão.
              var yI = yBox + 15;
              var lenI = compCorredica(profUtil - yI - folgaFundoC);
              var zI = zBox + hbG + 25;
              var ix0 = vm.il + 12.5, ix1 = vm.ir - 12.5, iW = ix1 - ix0;
              var cursoG = Math.round(lenC * 0.85);
              var cursoI = Math.round(Math.min(lenI * 0.85, cursoG + yI - (reg.y0 < 0 ? 0 : reg.y0) - 20));
              if (lenI && cursoI > 80) {
                var cjI = fab.conjunto({ nome: 'Gaveta interna ' + seqGav, tipo: 'corre', curso: cursoI, requer: cjG, vao: vi, col: colIdx0, secao: j });
                cont.corredicas[lenI] = (cont.corredicas[lenI] || 0) + 1;
                var oi = 'Gaveta interna do ' + nomeG.toLowerCase();
                fab.chapa({ nome: 'Lateral gaveta interna', grupo: 'gaveta', mat: 'gaveta', eixoEsp: 'x', x: ix0, y: yI, z: zI, dx: Tg, dy: lenI, dz: hI, veio: 'y', fitas: ['y'], vao: vi, col: colIdx0, secao: j, conj: cjI, obs: oi });
                fab.chapa({ nome: 'Lateral gaveta interna', grupo: 'gaveta', mat: 'gaveta', eixoEsp: 'x', x: ix1 - Tg, y: yI, z: zI, dx: Tg, dy: lenI, dz: hI, veio: 'y', fitas: ['y'], vao: vi, col: colIdx0, secao: j, conj: cjI, obs: oi });
                fab.chapa({ nome: 'Frente gaveta interna', grupo: 'gaveta', mat: 'gaveta', eixoEsp: 'y', x: ix0 + Tg, y: yI, z: zI, dx: iW - 2 * Tg, dy: Tg, dz: hI, veio: 'x', fitas: ['x', 'x'], vao: vi, col: colIdx0, secao: j, conj: cjI, obs: oi });
                fab.chapa({ nome: 'Traseira gaveta interna', grupo: 'gaveta', mat: 'gaveta', eixoEsp: 'y', x: ix0 + Tg, y: yI + lenI - Tg, z: zI, dx: iW - 2 * Tg, dy: Tg, dz: hI, veio: 'x', fitas: ['x'], vao: vi, col: colIdx0, secao: j, conj: cjI, obs: oi });
                fab.chapa({ nome: 'Fundo gaveta interna', grupo: 'gaveta', mat: 'fundoGaveta', eixoEsp: 'z', x: ix0 + Tg - 8, y: yI + Tg - 8, z: zI + 8, dx: iW - 2 * Tg + 16, dy: lenI - 2 * Tg + 16, dz: Fg, fitas: [], vao: vi, col: colIdx0, secao: j, conj: cjI, obs: oi });
                corredicasVisuais(vm.il, vm.ir, zI + 8, yI, lenI, cjI, refs, hI - 16);
                R.elementos.push({ tipo: 'interna', nome: 'Gaveta interna oculta', col: colIdx0, frenteW: regW, frenteH: fh, alturaInterna: hI, larguraInterna: iW, corredica: lenC, corredicaInterna: lenI,
                  texto: 'Fica atrás da frente do gavetão, presa nas laterais do móvel com corrediças próprias (' + lenI + ' mm). Abre depois do gavetão e para 20 mm antes da frente dele. Recuo de 15 mm.' });
                info(rot + ': gavetão com gaveta interna — a interna (80 mm) fica presa nas laterais, acima da caixa do gavetão, e só abre com ele aberto.', ref);
              } else aviso(rot + ': o gavetão não tem profundidade para gaveta interna.', ref);
            }
          }
        }

        // ------------------------------------------------ TEMPEROS / FRUTEIRA / LIXEIRA (aramados de correr)
        else if (cfg.tipo === 'temperos' || cfg.tipo === 'fruteira' || cfg.tipo === 'lixeira') {
          puxadorConta();
          var lenA = compCorredica(profUtil - yInt - folgaFundoC);
          if (!lenA) erro(rot + ': profundidade insuficiente para aramado de correr.', ref);
          var nomeA = { temperos: 'Porta-temperos', fruteira: 'Fruteira', lixeira: 'Lixeira' }[cfg.tipo];
          var cjA = fab.conjunto({ nome: nomeA, tipo: 'corre', curso: Math.round(lenA * 0.85), vao: vi, col: colIdx0, secao: j });
          var fa = frente({ nome: 'Frente ' + nomeA.toLowerCase(), x: reg.x0, y0: reg.y0, z: reg.z0, w: regW, h: regH, veio: veioF,
            vao: vi, col: colIdx0, secao: j, conj: cjA, obs: nomeA + ' de correr', meta: { tipo: cfg.tipo } });
          aplicarPuxador(fa, { x: reg.x0, z: reg.z0, w: regW, h: regH, y0: reg.y0, conj: cjA, tipoFrente: 'gaveta', vao: vi, col: colIdx0, secao: j });
          var bibA = spec.leve ? null : bibOk(cfg.bib);
          if (lenA && bibA) {
            // porta-temperos / lixeira do fabricante (.skp): o kit já vem com as corrediças. Entra no tamanho
            // real, centralizado na largura e apoiado na base do vão; anda junto com a frente.
            var hA = itCorre - sm.ib - 20;
            fab.objeto({ nome: nomeA + ' ' + bibA.nome, grupo: 'ferragem', mat: 'aramado', x: vm.il, y: yInt, z: sm.ib + 5, dx: vm.largInt, dy: lenA, dz: hA,
              conj: cjA, vao: vi, col: colIdx0, secao: j, biblio: bibDe(bibA, { apoiar: 'z' }) });
            var mdA = bibA.medidas.map(Number);
            if (Math.min(mdA[0], mdA[1], mdA[2]) > vm.largInt + 1) aviso(rot + ': o modelo "' + bibA.nome + '" (' + mdA.map(Math.round).join(' × ') + ' mm) não cabe no vão de ' + fmtCm(vm.largInt) + ' interno. Por quê: o kit do fabricante tem largura fixa; aumente a coluna ou escolha outro modelo.', ref);
            cont.bibAramados = cont.bibAramados || [];
            cont.bibAramados.push(nomeA + ' ' + bibA.nome + (bibA.marca ? ' (' + bibA.marca + ')' : ''));
            R.elementos.push({ tipo: cfg.tipo, nome: nomeA + ' ' + bibA.nome, col: colIdx0, frenteW: regW, frenteH: regH, corredica: lenA, cestos: cfg.cestos || 0, baldes: cfg.baldes || 0,
              texto: nomeA + ' ' + bibA.nome + (bibA.marca ? ' (' + bibA.marca + ')' : '') + ', kit do fabricante com corrediças próprias; confira a medida mínima do vão no catálogo.' });
          } else if (lenA) {
            cont.corredicas[lenA] = (cont.corredicas[lenA] || 0) + 1;
            var ax0 = vm.il + 12.5, ax1 = vm.ir - 12.5, aW = ax1 - ax0;
            corredicasVisuais(vm.il, vm.ir, sm.ib + 15, yInt, lenA, cjA, refs);
            if (cfg.tipo === 'lixeira') {
              var nb = Math.max(1, Math.min(2, cfg.baldes || 1));
              var hBalde = Math.min(itCorre - sm.ib - 80, 420);
              if (hBalde < 150) { erro(rot + ': vão de ' + fmtCm(itCorre - sm.ib) + ' é baixo demais para lixeira de extração (pede uns 25 cm ou mais).', ref); return; }
              var bwid = (aW - 30 - (nb - 1) * 10) / nb;
              var bdep = Math.min(lenA - 40, 330);
              var litrosTot = 0;
              for (var b = 0; b < nb; b++) {
                var litros = Math.round(bwid * bdep * hBalde / 1e6 * 0.85);
                litrosTot += litros;
                var bxl = ax0 + 15 + b * (bwid + 10);
                fab.objeto({ nome: 'Cesto lixeira ' + litros + ' L', grupo: 'ferragem', mat: 'plastico', x: bxl + 4, y: yInt + 34, z: sm.ib + 46, dx: bwid - 8, dy: bdep - 8, dz: hBalde - 14, conj: cjA, vao: vi, col: colIdx0, secao: j });
                fab.objeto({ nome: 'Aba do cesto lixeira', grupo: 'ferragem', mat: 'plastico', x: bxl, y: yInt + 30, z: sm.ib + 46 + hBalde - 14, dx: bwid, dy: bdep, dz: 12, conj: cjA, vao: vi, col: colIdx0, secao: j });
                cont.lixeiras.push(litros);
              }
              // base aramada: dois trilhos laterais sobre as corrediças e varões transversais que seguram os cestos
              var rA = { grupo: 'ferragem', mat: 'aramado', conj: cjA, vao: vi, col: colIdx0, secao: j };
              fab.objeto(Object.assign({ nome: 'Trilho aramado', x: ax0, y: yInt + 10, z: sm.ib + 30, dx: 10, dy: lenA - 20, dz: 10 }, rA));
              fab.objeto(Object.assign({ nome: 'Trilho aramado', x: ax1 - 10, y: yInt + 10, z: sm.ib + 30, dx: 10, dy: lenA - 20, dz: 10 }, rA));
              for (var tv2 = 0; tv2 < 4; tv2++) fab.objeto(Object.assign({ nome: 'Varão aramado', x: ax0 + 10, y: yInt + 25 + (lenA - 60) * tv2 / 3, z: sm.ib + 34, dx: aW - 20, dy: 5, dz: 5 }, rA));
              R.elementos.push({ tipo: 'lixeira', nome: 'Lixeira embutida', col: colIdx0, frenteW: regW, frenteH: regH, baldes: nb, litros: litrosTot, alturaBalde: hBalde, corredica: lenA,
                texto: nb + ' cesto(s) com tampa basculante, total ~' + litrosTot + ' L; corrediça de extração total de ' + lenA + ' mm. Não instalar sob a cuba sem conferir sifão e registros.' });
              if (sm.altInt < 450) aviso(rot + ': lixeira com só ' + fmtCm(sm.altInt) + ' de altura interna (cestos comuns pedem ≥ 45 cm).', ref);
              if (vm.largInt < 300) aviso(rot + ': lixeira em vão de ' + fmtCm(vm.largInt) + ' interno (mín. ~30 cm).', ref);
            } else {
              var nc = Math.max(1, Math.min(6, cfg.cestos || 3));
              var hCesto = cfg.tipo === 'fruteira' ? 140 : 90;
              var vaoLiv = itCorre - sm.ib - 60;
              var rT = { grupo: 'ferragem', mat: 'aramado', conj: cjA, vao: vi, col: colIdx0, secao: j };
              var zQ0 = sm.ib + 15, zQ1 = itCorre - 30, hQ = zQ1 - zQ0;
              var yQf = yInt + 4, yQt = yInt + lenA - 14;
              // quadros (frontal, preso atrás da frente, e traseiro): dois montantes + travessas em cima e embaixo
              [yQf, yQt].forEach(function (yq) {
                fab.objeto(Object.assign({ nome: 'Montante aramado', x: ax0, y: yq, z: zQ0, dx: 10, dy: 10, dz: hQ }, rT));
                fab.objeto(Object.assign({ nome: 'Montante aramado', x: ax1 - 10, y: yq, z: zQ0, dx: 10, dy: 10, dz: hQ }, rT));
                fab.objeto(Object.assign({ nome: 'Travessa aramado', x: ax0 + 10, y: yq, z: zQ1 - 10, dx: aW - 20, dy: 10, dz: 10 }, rT));
                fab.objeto(Object.assign({ nome: 'Travessa aramado', x: ax0 + 10, y: yq, z: zQ0, dx: aW - 20, dy: 10, dz: 10 }, rT));
              });
              // trilhos inferiores ligando os quadros (correm sobre as corrediças)
              fab.objeto(Object.assign({ nome: 'Trilho aramado', x: ax0, y: yQf + 10, z: zQ0, dx: 10, dy: yQt - yQf - 10, dz: 10 }, rT));
              fab.objeto(Object.assign({ nome: 'Trilho aramado', x: ax1 - 10, y: yQf + 10, z: zQ0, dx: 10, dy: yQt - yQf - 10, dz: 10 }, rT));
              var bordaC = cfg.tipo === 'fruteira' ? 110 : 60;
              var cx0 = ax0 + 12, cx1 = ax1 - 12, cW = cx1 - cx0, cy0 = yQf + 12, cy1 = yQt - 2, cL = cy1 - cy0;
              var nVar = Math.max(3, Math.floor(cW / 22));
              for (var cc2 = 0; cc2 < nc; cc2++) {
                var zc2 = zQ0 + 20 + (vaoLiv - hCesto) * (nc === 1 ? 0 : cc2 / (nc - 1));
                // fundo: varões no sentido da profundidade, sobre duas travessas
                fab.objeto(Object.assign({ nome: 'Travessa do cesto', x: cx0, y: cy0 + 10, z: zc2, dx: cW, dy: 5, dz: 5 }, rT));
                fab.objeto(Object.assign({ nome: 'Travessa do cesto', x: cx0, y: cy1 - 15, z: zc2, dx: cW, dy: 5, dz: 5 }, rT));
                for (var vv = 0; vv < (spec.leve ? 0 : nVar); vv++) fab.objeto(Object.assign({ nome: 'Varão do cesto', x: cx0 + 2 + (cW - 8) * vv / (nVar - 1), y: cy0, z: zc2 + 5, dx: 4, dy: cL, dz: 4 }, rT));
                // borda: grade baixa nas laterais, mais alta na frente e atrás (segura os frascos)
                fab.objeto(Object.assign({ nome: 'Borda do cesto', x: cx0, y: cy0, z: zc2 + 5, dx: 5, dy: cL, dz: bordaC * 0.6 }, rT));
                fab.objeto(Object.assign({ nome: 'Borda do cesto', x: cx1 - 5, y: cy0, z: zc2 + 5, dx: 5, dy: cL, dz: bordaC * 0.6 }, rT));
                fab.objeto(Object.assign({ nome: 'Borda do cesto', x: cx0 + 5, y: cy0, z: zc2 + 5, dx: cW - 10, dy: 5, dz: bordaC }, rT));
                fab.objeto(Object.assign({ nome: 'Borda do cesto', x: cx0 + 5, y: cy1 - 5, z: zc2 + 5, dx: cW - 10, dy: 5, dz: bordaC }, rT));
              }
              if (cfg.tipo === 'temperos') { cont.temperos++; if (vm.largInt > 350) dica(rot + ': porta-temperos costuma ter 15–30 cm de largura.', ref); if (vm.largInt < 150) erro(rot + ': porta-temperos com ' + fmtCm(vm.largInt) + ' de vão interno. Por quê: tirando corrediças e o aramado, sobra menos que um frasco de tempero (~5 cm); use no mínimo 15 cm (ideal 20 cm).', ref); else if (vm.largInt < 200) aviso(rot + ': porta-temperos com ' + fmtCm(vm.largInt) + ' de vão: cabe só uma fila de frascos pequenos (ideal 20 cm).', ref);
                var alturaNivel = vaoLiv / nc - 20; if (alturaNivel < 110) aviso(rot + ': com ' + nc + ' cestos, cada nível fica com ' + fmtCm(alturaNivel) + ' de altura para os frascos. Por quê: frasco de tempero tem 10–12 cm; tire um cesto.', ref); }
              else cont.fruteiras++;
              R.elementos.push({ tipo: cfg.tipo, nome: nomeA, col: colIdx0, frenteW: regW, frenteH: regH, cestos: nc, corredica: lenA,
                texto: nc + ' cesto(s) aramado(s) cromado(s); corrediça de extração total de ' + lenA + ' mm, montada no fundo/lateral.' + (cfg.tipo === 'temperos' ? ' Frasco de até ~' + Math.round(vaoLiv / nc - 20) + ' mm de altura por nível.' : '') });
            }
          }
        }

        // ------------------------------------------------ NICHOS
        else if (cfg.tipo === 'nicho') {
          interior();
          if (cfg.moldura) {
            var mw = 40;
            var mx0 = vm.x0 + (extEsq ? 0 : 0), mx1 = vm.x1;
            var mz0 = sm.z0, mz1 = sm.z1;
            var mwE = extEsq ? mw : mw / 2, mwD = extDir ? mw : mw / 2, mwB = extBaixo ? mw : mw / 2, mwT = extTopo ? mw : mw / 2;
            fab.chapa({ nome: 'Moldura horizontal', grupo: 'frente', mat: 'frente', eixoEsp: 'y', x: mx0, y: -Tf, z: mz1 - mwT, dx: mx1 - mx0, dy: Tf, dz: mwT, veio: 'x', fitas: ['x', 'x'], vao: vi, col: colIdx0, secao: j });
            fab.chapa({ nome: 'Moldura horizontal', grupo: 'frente', mat: 'frente', eixoEsp: 'y', x: mx0, y: -Tf, z: mz0, dx: mx1 - mx0, dy: Tf, dz: mwB, veio: 'x', fitas: ['x', 'x'], vao: vi, col: colIdx0, secao: j });
            fab.chapa({ nome: 'Moldura vertical', grupo: 'frente', mat: 'frente', eixoEsp: 'y', x: mx0, y: -Tf, z: mz0 + mwB, dx: mwE, dy: Tf, dz: mz1 - mz0 - mwB - mwT, veio: 'z', fitas: ['z', 'z'], vao: vi, col: colIdx0, secao: j });
            fab.chapa({ nome: 'Moldura vertical', grupo: 'frente', mat: 'frente', eixoEsp: 'y', x: mx1 - mwD, y: -Tf, z: mz0 + mwB, dx: mwD, dy: Tf, dz: mz1 - mz0 - mwB - mwT, veio: 'z', fitas: ['z', 'z'], vao: vi, col: colIdx0, secao: j });
          }
        }
        else if (cfg.tipo === 'arco' || cfg.tipo === 'espelho') {
          var aw = vm.largInt;
          var rr = aw / 2;
          var ah = Math.min(sm.altInt, rr + 80);
          var nSeg = 24;
          var pts = [[0, 0]];
          for (var sgi = 1; sgi < nSeg; sgi++) {
            var ang = Math.PI - Math.PI * sgi / nSeg;
            pts.push([r1(rr + rr * Math.cos(ang)), r1(rr * Math.sin(ang))]);
          }
          pts.push([aw, 0], [aw, ah], [0, ah]);
          fab.chapa({ nome: 'Arco frontal', grupo: 'caixa', mat: matExt, eixoEsp: 'y', x: vm.il, y: yInt, z: sm.it - ah, dx: aw, dy: T, dz: ah, veio: 'x', fitas: [],
            vao: vi, col: colIdx0, secao: j, forma: { plano: 'xz', pts: pts, arco: true }, obs: 'Usinado em CNC (raio ' + fmtMm(rr) + ')' });
          if (cfg.tipo === 'espelho') {
            var ez0 = sm.ib + 20, ez1 = sm.it - 4;
            var eh = ez1 - ez0, ew = aw - 8;
            var er = ew / 2, ebase = eh - er;
            // garante polígono (0,0) -> (ew,0) -> arco de (ew,ebase) até (0,ebase)
            var poly = [[0, 0], [ew, 0]];
            for (var sk = 0; sk <= nSeg; sk++) { var a3 = Math.PI * sk / nSeg; poly.push([r1(er + er * Math.cos(a3)), r1(ebase + er * Math.sin(a3))]); }
            fab.objeto({ nome: 'Espelho em arco 4 mm', grupo: 'ferragem', mat: 'espelho', x: vm.il + 4, y: profUtil - 6, z: ez0, dx: ew, dy: 4, dz: eh, vao: vi, col: colIdx0, secao: j,
              forma: { plano: 'xz', pts: poly, arco: true }, obs: 'Espelho lapidado colado no fundo' });
            cont.espelhoM2 += ew * eh / 1e6;
          } else {
            prateleirasMoveis(Math.min(cfg.prateleiras, Math.max(0, Math.floor((sm.altInt - ah) / 250))), sm.it - ah);
          }
        }
        else if (cfg.tipo === 'painel') {
          fab.chapa({ nome: 'Painel', grupo: 'frente', mat: 'frente', eixoEsp: 'y', x: vm.il, y: profUtil - Tf, z: sm.ib, dx: vm.largInt, dy: Tf, dz: sm.altInt, veio: veioF, fitas: [], vao: vi, col: colIdx0, secao: j, obs: 'Painel de fundo no material das frentes' });
        }
        else if (cfg.tipo === 'forno') {
          if (vm.largInt < 560) aviso(rot + ': nicho de forno com ' + fmtCm(vm.largInt) + ' de largura interna — fornos de embutir pedem em geral 56–57 cm.', ref);
          if (sm.altInt < 585) aviso(rot + ': nicho de forno com ' + fmtCm(sm.altInt) + ' de altura interna — o padrão é ~59–60 cm.', ref);
          if (profUtil < 550) aviso(rot + ': profundidade útil de ' + fmtCm(profUtil) + ' pode ser insuficiente para forno (≥ 55 cm).', ref);
          R.eletros.push({ tipo: 'Forno de embutir', col: colIdx0, largura: vm.largInt, altura: sm.altInt, prof: profUtil, recomendado: '560–570 × 590–600 × ≥ 550 mm', obs: 'Respiro: grade no rodapé, vão de 20 × 35 cm na chapa de baixo, atrás, e 10 cm livres no fundo; tomada 20 A ao lado do nicho' });
          // respiro (ventilação do forno): o ar entra pela grade do rodapé, sobe por trás e sai em cima
          cont.respiros = (cont.respiros || []).concat([{ x0: vm.il, x1: vm.ir, z0: sm.z0, z1: sm.z1 }]);
        }
        else if (cfg.tipo === 'livre') {
          if (j !== 0) erro(rot + ': o vão livre precisa ser a faixa de baixo da coluna (ele vai até o piso).', ref);
          if (spec.tipo === 'escrivaninha') {
            if (vm.largInt < 600) aviso(rot + ': vão para as pernas com ' + fmtCm(vm.largInt) + '. O recomendado é pelo menos 60 cm (ideal 80 cm), para a cadeira entrar e as pernas não baterem nas laterais.', ref);
            if (sm.it < 650) aviso(rot + ': altura livre de ' + fmtCm(sm.it) + ' embaixo do tampo. Escrivaninha pede 65–70 cm livres para as pernas e o braço da cadeira.', ref);
            if (H < 700 || H > 780) dica('Escrivaninha com ' + fmtCm(H) + ' de altura: o confortável para trabalhar é entre 72 e 76 cm (tampo pronto).');
          }
        }
        else if (cfg.tipo === 'lavaloucas' || cfg.tipo === 'fogao') {
          // vão até o piso, sem base nem frente: o aparelho entra entre as laterais
          var op = ELETROS_VAO[cfg.tipo], tam = cfg.tamanho && op[cfg.tamanho] ? cfg.tamanho : (cfg.tipo === 'fogao' ? '76' : '60');
          var ap = op[tam], folgaLe = (vm.largInt - ap.largura) / 2;
          if (j !== 0) erro(rot + ': o vão do ' + (cfg.tipo === 'fogao' ? 'fogão' : 'lava-louças') + ' precisa ser a faixa de baixo (o aparelho apoia no piso).', ref);
          if (folgaLe < 0) erro(rot + ': ' + ap.nome.toLowerCase() + ' (' + fmtCm(ap.largura) + ') não cabe no vão de ' + fmtCm(vm.largInt) + '. Por quê: o aparelho não entra; aumente a coluna para ' + fmtCm(ap.largura + 2 * (cfg.tipo === 'fogao' ? 10 : 2) + T) + '.', ref);
          else if (cfg.tipo === 'lavaloucas' && folgaLe > 15) aviso(rot + ': vão de ' + fmtCm(vm.largInt) + ' para lava-louças de ' + fmtCm(ap.largura) + ' — sobra ' + fmtCm(folgaLe * 2) + '. Por quê: o painel da porta e os parafusos de fixação pedem o vão justo (+ 0 a 2 cm).', ref);
          if (cfg.tipo === 'fogao' && folgaLe < 10 && folgaLe >= 0) aviso(rot + ': folga de ' + fmtCm(folgaLe) + ' de cada lado do fogão — deixe pelo menos 1 cm (calor e limpeza).', ref);
          if (sm.it < ap.altura) aviso(rot + ': altura livre de ' + fmtCm(sm.it) + ' para ' + ap.nome.toLowerCase() + ' de ' + fmtCm(ap.altura) + '. Por quê: o aparelho não passa embaixo do tampo; confira os pés reguláveis.', ref);
          R.eletros.push({ tipo: ap.nome, col: colIdx0, largura: vm.largInt, altura: sm.it, prof: D, aparelho: ap,
            recomendado: cfg.tipo === 'fogao' ? 'aparelho + 1 cm de cada lado; tampo recortado/interrompido' : 'aparelho + 0 a 2 cm; painel na porta opcional',
            obs: cfg.tipo === 'fogao' ? 'Ponto de gás e tomada atrás, a ~30 cm do piso; laterais revestidas (calor).' : 'Água, esgoto e tomada no módulo ao lado (pia), a 30–60 cm do piso.' });
        }
        else if (cfg.tipo === 'geladeira') {
          var ge = cfg.eletro || { largura: 700, altura: 1800, profundidade: 700 };
          var livreH = sm.it; // vai até o piso
          var folgaL = (vm.largInt - ge.largura) / 2, folgaT = livreH - ge.altura;
          if (j !== 0) erro(rot + ': o nicho de geladeira precisa ser a faixa de baixo da coluna (a geladeira apoia no piso).', ref);
          if (folgaL < 0) erro(rot + ': geladeira de ' + fmtCm(ge.largura) + ' não cabe no vão de ' + fmtCm(vm.largInt) + '.', ref);
          else if (folgaL < 20) aviso(rot + ': folga lateral de ' + fmtCm(folgaL) + ' de cada lado — deixe pelo menos 2 cm (e confira o manual do aparelho).', ref);
          if (folgaT < 0) erro(rot + ': geladeira de ' + fmtCm(ge.altura) + ' de altura não cabe (vão livre ' + fmtCm(livreH) + ').', ref);
          else if (folgaT < 50) aviso(rot + ': folga em cima de ' + fmtCm(folgaT) + ' — deixe pelo menos 5 cm para ventilação.', ref);
          if (ge.profundidade > D) info(rot + ': a geladeira (' + fmtCm(ge.profundidade) + ' de profundidade) fica ' + fmtCm(ge.profundidade + 50 - D) + ' à frente do móvel, contando 5 cm atrás para ventilação.', ref);
          dica(rot + ': do lado da dobradiça da geladeira, deixe espaço para a porta abrir 90° e as gavetas internas saírem (confira no manual).', ref);
          R.eletros.push({ tipo: 'Geladeira', col: colIdx0, largura: vm.largInt, altura: livreH, prof: D, aparelho: ge, folgaLateral: folgaL, folgaTopo: folgaT,
            recomendado: 'aparelho + 2 cm de cada lado e + 5 cm em cima', obs: 'Sem base nem rodapé no nicho; tomada a 20–30 cm do piso, atrás, fora do eixo do compressor.' });
        }
        else if (cfg.tipo === 'micro') {
          if (sm.altInt < 380) aviso(rot + ': nicho de micro-ondas com ' + fmtCm(sm.altInt) + ' de altura interna (comum 38–46 cm).', ref);
          if (vm.largInt < 500) aviso(rot + ': nicho de micro-ondas com ' + fmtCm(vm.largInt) + ' de largura interna (comum ≥ 50 cm).', ref);
          R.eletros.push({ tipo: 'Micro-ondas', col: colIdx0, largura: vm.largInt, altura: sm.altInt, prof: profUtil, recomendado: '≥ 500 × 380–460 mm', obs: 'Deixe ~5 cm livres atrás/acima para ventilação; tomada acessível' });
        }
      });
    });

    if (vaosLargosPrat.length) {
      var uq = vaosLargosPrat.filter(function (v, k, a) { return a.indexOf(v) === k; });
      // até 1,20 m (portas em par de 60 cm) é comum na marcenaria: dica; acima disso, aviso
      (maxVaoPrat > 1200 ? aviso : dica)('Prateleira com vão livre de até ' + fmtCm(maxVaoPrat) + ' (coluna ' + uq.map(function (v) { return v + 1; }).join(', ') + '). Por quê: MDF 18 mm com livros ou louça faz barriga com o tempo acima de ~80 cm. Use prateleira de 25 mm, cantoneira no meio ou divisória.');
    }
    if (temTravCava) {
      // só atrás das colunas que têm frente na faixa de cima (porta, gaveta, aramado...)
      var comFrente = { portas: 1, gavetas: 1, basculante: 1, temperos: 1, lixeira: 1, fruteira: 1 };
      var trechos = [], tr0 = null;
      vaosM.forEach(function (vm) {
        var top = vm.secoes[vm.secoes.length - 1];
        if (comFrente[top.cfg.tipo]) {
          var a0 = Math.max(T + calcoCanto, vm.x0), a1 = Math.min(L - T - calcoCanto, vm.x1);
          if (tr0 && Math.abs(tr0[1] - a0) < 0.01) tr0[1] = a1; else { tr0 = [a0, a1]; trechos.push(tr0); }
        } else tr0 = null;
      });
      trechos.forEach(function (tq) {
        var tc = dividirSobreApoios(tq[0], tq[1], divs, maxEmenda);
        tc.pedacos.forEach(function (pc) {
          fab.chapa({ nome: 'Travessa da cava', grupo: 'caixa', mat: matInt, eixoEsp: 'y', x: pc[0], y: yInt + 2, z: topoTravCava, dx: pc[1] - pc[0], dy: T, dz: 76, veio: 'x', fitas: ['x'], obs: (pc[1] - pc[0]) > usavelC ? 'Peça de chapa emendada' : 'Fecha o vão da cava' });
        });
      });
    }

    // ================================================================
    // BASE / RODAPÉ / PÉS / RODA-TETO
    // ================================================================
    var nPes = 0;
    if (temBase) {
      var rec = spec.base.recuo;
      if (bt === 'rodape') {
        var rdDiv = dividirSobreApoios(0, L, divs, maxEmenda);
        tirarSemBase(rdDiv.pedacos).forEach(function (pc) {
          fab.chapa({ nome: 'Rodapé frontal', grupo: 'rodape', mat: matExt, eixoEsp: 'y', x: pc[0], y: rec, z: 0, dx: pc[1] - pc[0], dy: T, dz: z0, veio: 'x', fitas: ['x'] });
        });
        (cont.respiros || []).filter(function (rs, k, arr) { return arr.findIndex(function (o2) { return Math.abs(o2.x0 - rs.x0) < 1 && Math.abs(o2.x1 - rs.x1) < 1; }) === k; }).forEach(function (rs) {
          var gw = Math.min(400, rs.x1 - rs.x0 - 40), gh = Math.min(60, z0 - 30);
          if (gw > 100 && gh > 20) fab.objeto({ nome: 'Grade de ventilação do forno', grupo: 'ferragem', mat: 'metal', x: (rs.x0 + rs.x1) / 2 - gw / 2, y: rec - 2, z: (z0 - gh) / 2, dx: gw, dy: 2, dz: gh, obs: 'respiro do forno: entrada de ar pelo rodapé' });
        });
        tirarSemBase(L > usavelC ? [[0, usavelC], [usavelC, L]] : [[0, L]]).forEach(function (pc) {
          fab.chapa({ nome: 'Rodapé traseiro', grupo: 'rodape', mat: matInt, eixoEsp: 'y', x: pc[0], y: Dc - T - 20, z: 0, dx: pc[1] - pc[0], dy: T, dz: z0, veio: 'x', fitas: [] });
        });
        var apoiosX = [0].concat(divs.map(function (d) { return d - T / 2; })).concat([L - T]);
        apoiosX.forEach(function (ax) {
          fab.chapa({ nome: 'Travessa de rodapé', grupo: 'rodape', mat: matInt, eixoEsp: 'x', x: ax, y: rec + T, z: 0, dx: T, dy: Dc - T - 20 - rec - T, dz: z0, veio: 'y', fitas: [] });
        });
        if (spec.ambiente === 'cozinha' && (z0 < 80 || rec < 40)) dica('Cozinha: sóculo de ~10 × 10 cm (altura × recuo) evita chutes e facilita a limpeza.');
      } else {
        nPes = 2 * (divs.length + 2);
        var pxs = [T / 2].concat(divs).concat([L - T / 2]);
        pxs.forEach(function (px) {
          [rec + 40, Dc - 60].forEach(function (py) {
            fab.objeto({ nome: 'Pé regulável', grupo: 'ferragem', mat: 'plastico', x: clamp(px - 20, 0, L - 40), y: py - 20, z: 0, dx: 40, dy: 40, dz: z0 });
          });
        });
        tirarSemBase(L > usavelC ? [[0, usavelC], [usavelC, L]] : [[0, L]]).forEach(function (pc) {
          fab.chapa({ nome: 'Saia de rodapé', grupo: 'rodape', mat: matExt, eixoEsp: 'y', x: pc[0], y: rec, z: 0, dx: pc[1] - pc[0], dy: T, dz: z0 - 5, veio: 'x', fitas: ['x'], obs: 'Fixada com clipes nos pés' });
        });
        info(nPes + ' pés reguláveis (um em cada canto de lateral/divisória) com saia de rodapé clipada.');
      }
    }
    if (bt === 'suspenso') {
      if (tipo === 'balcao' || tipo === 'gabinete') info('Móvel suspenso: fixe na parede com suporte oculto/cantoneira reforçada e confira a alvenaria.');
    }
    if (hRT) {
      var rtr = spec.rodaTeto.recuo;
      var rtDiv = dividirSobreApoios(0, L, divs, maxEmenda);
      rtDiv.pedacos.forEach(function (pc) {
        fab.chapa({ nome: 'Roda-teto', grupo: 'rodape', mat: matExt, eixoEsp: 'y', x: pc[0], y: rtr, z: zTop, dx: pc[1] - pc[0], dy: T, dz: hRT, veio: 'x', fitas: ['x'] });
      });
      // estrutura do fechamento: apoio em cada ponta e sobre cada divisória (como no detalhe de fechamento recuado)
      var apoiosRT = [0, L - T];
      if (rtr >= 40) divs.forEach(function (xc) { if (xc - T / 2 > T + 50 && xc + T / 2 < L - T - 50) apoiosRT.push(xc - T / 2); });
      apoiosRT.forEach(function (x) {
        fab.chapa({ nome: 'Apoio roda-teto', grupo: 'rodape', mat: matInt, eixoEsp: 'x', x: x, y: rtr + T, z: zTop, dx: T, dy: Math.max(50, Dc - rtr - T - 20), dz: hRT, veio: 'y', fitas: [], obs: rtr >= 40 ? 'estrutura do fechamento superior recuado' : '' });
      });
      if (rtr >= 40) info('Fechamento superior recuado ' + fmtCm(rtr) + ' com ' + fmtCm(hRT) + ' de altura, estruturado com ' + apoiosRT.length + ' apoios (um em cada divisória).');
      dica('Roda-teto de ' + fmtCm(hRT) + ': deixe folga para nivelar com o forro e acabamento recortado no local.');
    }

    // ================================================================
    // ILUMINAÇÃO (fita de LED em perfil de alumínio)
    // ================================================================
    if (led.ativo) {
      var corLed = TEMP_LED[led.temperatura] || TEMP_LED[4000];
      MATERIAIS_FIXOS.led = { nome: 'LED ' + led.temperatura + 'K', cor: corLed };
      var ledW = 12, ledH = led.tipo === 'embutido' ? 10 : 8;
      var yLed = function (y0, prof) { return led.posicao === 'frente' ? y0 + 40 : (led.posicao === 'meio' ? y0 + prof / 2 - ledW / 2 : y0 + prof - 20 - ledW); };
      var trechosLed = [];
      if (led.local === 'bancada') {
        // perfil de sobrepor no plano das frentes, logo abaixo do tampo: as frentes descem 30 mm e a luz lava as portas
        fab.objeto({ nome: 'Perfil LED', grupo: 'led', mat: 'led', x: T + 20, y: -Tf, z: H - folgaTopoF + 6, dx: L - 2 * T - 40, dy: ledW, dz: ledH,
          obs: 'Fita ' + led.temperatura + 'K em perfil de sobrepor sob o tampo, com difusor leitoso; frentes 30 mm abaixo do tampo' });
        cont.ledMm += L - 2 * T - 40;
        if (fr.folgaTopo < 30) info('LED sob a bancada: as frentes de cima ficaram 30 mm abaixo do tampo para abrir a faixa de luz.');
      } else if (led.local === 'base') {
        trechosLed.push({ x0: T + 20, x1: L - T - 20, zFace: z0 + (temBase ? T : 0), y0: 0, prof: Dc, nome: 'sob o móvel' });
        // com rodapé, o perfil fica sob a base, na faixa do recuo à frente do rodapé (aparente, ilumina o piso)
        if (temBase) { trechosLed[0].zFace = z0; trechosLed[0].yFixo = Math.max(0, ((+spec.base.recuo || 0) - ledW) / 2); if ((+spec.base.recuo || 0) < ledW + 10) aviso('LED embaixo do móvel: o recuo do rodapé (' + fmtCm(+spec.base.recuo || 0) + ') não deixa a luz aparecer; use recuo de 5 cm ou mais.'); }
      } else {
        vaosM.forEach(function (vm) {
          vm.secoes.forEach(function (sm) {
            if (!/nicho|arco|painel/.test(sm.cfg.tipo)) return;
            var tetos = [sm.it];
            fab.lista.forEach(function (p) { if ((p.nome === 'Prateleira' || p.nome === 'Prateleira fixa') && p.col === vm.colunas[0].idx && p.secao === sm.idx) tetos.push(p.z); });
            tetos.forEach(function (zt) { trechosLed.push({ x0: vm.il + 20, x1: vm.ir - 20, zFace: zt, y0: yInt, prof: profUtil - yInt, teto: true, col: vm.colunas[0].idx }); });
          });
        });
      }
      trechosLed.forEach(function (tq) {
        if (tq.x1 - tq.x0 < 80) return;
        var zl = led.tipo === 'embutido' ? (tq.teto ? tq.zFace - ledH : tq.zFace) : (tq.teto ? tq.zFace - ledH : tq.zFace - ledH);
        if (!tq.teto && led.tipo === 'embutido') zl = tq.zFace; // rasgo na face de baixo da base
        fab.objeto({ nome: 'Perfil LED', grupo: 'led', mat: 'led', x: tq.x0, y: isNum(tq.yFixo) ? tq.yFixo : yLed(tq.y0, tq.prof), z: zl, dx: tq.x1 - tq.x0, dy: ledW, dz: ledH, col: tq.col,
          obs: 'Fita ' + led.temperatura + 'K em perfil ' + (led.tipo === 'embutido' ? 'embutido (rasgo 12 × 10 mm)' : 'sobreposto') + ' com difusor leitoso' });
        cont.ledMm += tq.x1 - tq.x0;
      });
      if (cont.ledMm) {
        R.elementos.push({ tipo: 'led', nome: 'Perfil de LED ' + (led.tipo === 'embutido' ? 'embutido' : 'sobreposto'), col: null,
          local: led.local === 'base' ? 'Embaixo do móvel' : (led.local === 'bancada' ? 'Sob a bancada, sobre as frentes' : 'Sob as prateleiras dos nichos'), posicao: led.posicao, temperatura: led.temperatura, montagem: led.tipo, metros: Math.round(cont.ledMm / 100) / 10,
          texto: (led.posicao === 'fundo' ? 'A 20 mm da borda do fundo: lava a parede e valoriza o revestimento. ' : led.posicao === 'frente' ? 'A 40 mm da frente: luz de tarefa sobre a bancada. ' : 'No meio da profundidade: luz difusa. ') +
            (led.tipo === 'embutido' ? 'Rasgo de 12 × 10 mm na face de baixo, parando 20 mm antes das laterais; perfil de alumínio rente à face, com difusor leitoso.' : 'Perfil sobreposto colado na face de baixo, com difusor leitoso.') });
        info('Iluminação: fita de LED ' + led.temperatura + 'K (' + (Math.round(cont.ledMm / 100) / 10).toString().replace('.', ',') + ' m) — prever a fonte (driver) em local ventilado e acessível e a passagem do fio pelo fundo.');
      }
    }

    // ================================================================
    // PEDRA
    // ================================================================
    if (spec.pedra.ativa && (tipo === 'balcao' || tipo === 'gabinete' || tipo === 'personalizado')) {
      var p = spec.pedra;
      var yp0 = frenteY0 - p.avancoFrente;
      var rP = p.cantos ? clamp(+p.raio || 50, 5, 300) : (cantosArred ? raioC + (p.avancoFrente || 0) : 0);
      var pedraInfo = PEDRAS[p.material] || PEDRAS['branco-prime'];
      spec.materiais.pedraSel = { nome: pedraInfo.nome, cor: pedraInfo.cor, veio: false };
      var xP0 = -p.avancoLados, wP = L + 2 * p.avancoLados, dP = D - yp0, eP = p.espessura;
      // recortes (cuba, cooktop, torneira e acessórios), em coordenadas da pedra (x, y a partir do canto)
      var recP = [], legP = [], nLeg = 0;
      function leg(txt) { nLeg++; legP.push(nLeg + ' · ' + txt); return nLeg; }
      function bateEmbaixo(nome, x0b, x1b, y0b, y1b, prof) {
        // o que está sob a bancada no volume ocupado pelo aparelho (gavetas, travessas, divisórias...)
        var zb = H - prof;
        return fab.lista.filter(function (q) {
          if (/^Cuba|^Torneira|^Cooktop/.test(q.nome)) return false;
          if (q.grupo === 'pedra' || q.grupo === 'frente' || q.grupo === 'fundo' || q.grupo === 'rodape' || q.grupo === 'led') return false;
          return q.x < x1b - 1 && q.x + q.dx > x0b + 1 && q.y < y1b - 1 && q.y + q.dy > y0b + 1 && q.z + q.dz > zb + 1 && q.z < H - 1;
        });
      }
      function avisarBate(nome, lista, prof) {
        // travessas sempre se recortam; divisória e lateral aceitam recorte raso (até 8 cm); o resto é conflito de verdade
        lista = lista.filter(function (q) {
          var recorta = /^Travessa/.test(q.nome) || (/^Divis|^Lateral (esq|dir)/.test(q.nome) && (prof || 999) <= 80) || /cuba/i.test(q.obs || '') && /^Divis/.test(q.nome) && (prof || 999) <= 250;
          if (recorta && (q.obs || '').indexOf('recorte p/ ' + nome.split(' ')[1]) < 0) q.obs = (q.obs ? q.obs + ' · ' : '') + 'recorte p/ ' + nome.split(' (')[0].replace(/^(a|o) /, '');
          return !recorta;
        });
        if (!lista.length) return;
        var nomes = []; lista.forEach(function (q) { var n0 = q.nome.replace(/ \d+$/, ''); if (nomes.indexOf(n0) < 0) nomes.push(n0); });
        erro('Marmoraria: ' + nome + ' bate em ' + nomes.slice(0, 4).join(', ').toLowerCase() + ' embaixo. Por quê: o aparelho desce sob a pedra e ocupa esse espaço; mude a posição, troque o modelo ou ajuste a marcenaria (ex.: sem gaveta embaixo).');
      }
      var cubaM = null;
      if (cubaAtiva) {
        var cbBib = spec.leve ? null : bibOk(spec.cuba.bib);
        var cb = cbBib ? itemDaBib(cbBib, 'cuba') : (CUBAS[spec.cuba.modelo] || null);
        var cw3 = cb ? cb.largura : spec.cuba.largura, cd3 = cb ? cb.profundidade : spec.cuba.profundidade, ch3 = cb ? cb.altura : (+spec.cuba.altura || 200), tipoCb = cb ? cb.tipo : (spec.cuba.tipo || 'embutir');
        var ycb = yp0 + Math.max(60, (dP - cd3) / 2 - 20), xcb = spec.cuba.centro - cw3 / 2;
        cubaM = { x0: xcb, x1: xcb + cw3, y0: ycb, y1: ycb + cd3 };
        if (tipoCb === 'apoio') recP.push({ tipo: 'valvula', pts: circulo(spec.cuba.centro - xP0, ycb + cd3 / 2 - yp0, 25) });
        var abaC = cb && cb.aba ? cb.aba : 0;
        if (abaC && tipoCb !== 'apoio') recP.push({ tipo: 'cuba', pts: retanguloArredondado(cw3 - 2 * abaC, cd3 - 2 * abaC, 25).map(function (q) { return [Math.round((xcb + abaC - xP0 + q[0]) * 10) / 10, Math.round((ycb + abaC - yp0 + q[1]) * 10) / 10]; }) });
        else if (tipoCb !== 'apoio') recP.push({ tipo: 'cuba', pts: tipoCb === 'semiencaixe' ? [[xcb - xP0, ycb + cd3 * 0.4 - yp0], [xcb + cw3 - xP0, ycb + cd3 * 0.4 - yp0], [xcb + cw3 - xP0, ycb + cd3 - yp0], [xcb - xP0, ycb + cd3 - yp0]] : retanguloArredondado(cw3, cd3, 30).map(function (q) { return [Math.round((xcb - xP0 + q[0]) * 10) / 10, Math.round((ycb - yp0 + q[1]) * 10) / 10]; }) });
        var nC1 = leg((cb ? cb.nome : 'Cuba ' + Math.round(cw3 / 10) + ' × ' + Math.round(cd3 / 10)) + (tipoCb === 'apoio' ? ' (sobre a pedra; furo da válvula Ø 50)' : ' · recorte ' + cw3 + ' × ' + cd3 + ' mm'));
        if (cbBib) fab.objeto({ nome: 'Cuba ' + cbBib.nome, grupo: 'ferragem', mat: 'metal', x: xcb, y: ycb, z: tipoCb === 'apoio' ? H + eP : H + eP + 2 - ch3, dx: cw3, dy: cd3, dz: ch3, obs: cb.nome + (cbBib.marca ? ' (' + cbBib.marca + ')' : '') + ' · item ' + nC1, biblio: bibDe(cbBib, { apoiar: 'z' }) });
        else if (tipoCb === 'apoio') fab.objeto({ nome: 'Cuba de apoio', grupo: 'ferragem', mat: 'louca', x: xcb, y: ycb, z: H + eP, dx: cw3, dy: cd3, dz: ch3, obs: cb ? cb.nome : '' });
        else if (tipoCb !== 'esculpida') fab.objeto({ nome: 'Cuba', grupo: 'ferragem', mat: tipoCb === 'embutir' && /louça/i.test(cb ? cb.nome : '') ? 'louca' : 'metal', x: xcb + 5, y: ycb + 5, z: H - ch3, dx: cw3 - 10, dy: cd3 - 10, dz: ch3, obs: (cb ? cb.nome : 'Cuba') + ' · item ' + nC1 });
        else fab.objeto({ nome: 'Cuba esculpida (pedra)', grupo: 'pedra', mat: 'pedraSel', x: xcb, y: ycb, z: H - ch3, dx: cw3, dy: cd3, dz: ch3 - 1, obs: 'esculpida com caimento para a válvula oculta' });
        if (tipoCb !== 'apoio') avisarBate('a cuba (' + Math.round(ch3 / 10) + ' cm de fundo)', bateEmbaixo('cuba', xcb, xcb + cw3, ycb, ycb + cd3, ch3 + 20), ch3 + 20);
        // torneira: na bancada (furo atrás da cuba) ou na parede
        var yTor = Math.min(yp0 + dP - 50, ycb + cd3 + 45);
        var torBib = spec.leve ? null : bibOk(p.torneiraBib);
        if (p.torneira !== 'parede' && yTor - 17.5 < ycb + cd3 + 15) aviso('Marmoraria: não sobra pedra atrás da cuba para o furo da torneira (precisa de uns 6 cm). Por quê: o furo encosta no recorte e a pedra trinca; use torneira de parede, cuba menos funda ou móvel mais fundo.');
        if (p.torneira !== 'parede') {
          recP.push({ tipo: 'torneira', pts: circulo(spec.cuba.centro - xP0, yTor - yp0, 17.5, 16) }); leg('Furo de torneira Ø 35' + (torBib ? ' · ' + torBib.nome : ''));
          if (torBib) { var mT = torBib.medidas.map(Number); fab.objeto({ nome: 'Torneira ' + torBib.nome, grupo: 'ferragem', mat: 'metal', x: spec.cuba.centro - mT[1] / 2, y: yTor - mT[2] / 2, z: H + eP, dx: mT[1], dy: mT[2], dz: mT[0], obs: torBib.nome + (torBib.marca ? ' (' + torBib.marca + ')' : ''), biblio: bibDe(torBib, { apoiar: 'z' }) }); }
          else fab.objeto({ nome: 'Torneira (bica alta)', grupo: 'ferragem', mat: 'metal', x: spec.cuba.centro - 20, y: yTor - 20, z: H + eP, dx: 40, dy: 40, dz: 300 });
        }
        else leg('Torneira de parede (ponto de água a ~' + Math.round((H + eP + 300) / 10) + ' cm do piso)');
      }
      var ckBib = p.cooktop && p.cooktop.ativo && !spec.leve ? bibOk(p.cooktop.bib) : null;
      var ck = p.cooktop && p.cooktop.ativo ? (ckBib ? itemDaBib(ckBib, 'cooktop') : (COOKTOPS[p.cooktop.modelo] || COOKTOPS.c4)) : null;
      if (ck) {
        var ccx = +p.cooktop.centro > 0 ? +p.cooktop.centro : clamp(cubaM ? (spec.cuba.centro < L / 2 ? L - 450 : 450) : L / 2, ck.larguraRec / 2 + 60, Math.max(ck.larguraRec / 2 + 60, L - ck.larguraRec / 2 - 60));
        var ycR = yp0 + Math.max(60, (dP - ck.profRec) / 2);
        recP.push({ tipo: 'cooktop', pts: [[ccx - ck.larguraRec / 2 - xP0, ycR - yp0], [ccx + ck.larguraRec / 2 - xP0, ycR - yp0], [ccx + ck.larguraRec / 2 - xP0, ycR + ck.profRec - yp0], [ccx - ck.larguraRec / 2 - xP0, ycR + ck.profRec - yp0]] });
        leg(ck.nome);
        if (ckBib) fab.objeto({ nome: 'Cooktop ' + ckBib.nome, grupo: 'ferragem', mat: 'vidro', x: ccx - ck.largura / 2, y: ycR + ck.profRec / 2 - ck.profundidade / 2, z: H + eP + 6 - ck.altura, dx: ck.largura, dy: ck.profundidade, dz: ck.altura, obs: ck.nome, biblio: bibDe(ckBib, { apoiar: 'z' }) });
        else fab.objeto({ nome: 'Cooktop', grupo: 'ferragem', mat: 'vidro', x: ccx - ck.larguraRec / 2 - 30, y: ycR - 30, z: H + eP, dx: ck.larguraRec + 60, dy: ck.profRec + 60, dz: 6, obs: ck.nome });
        if (cubaM && ccx + ck.larguraRec / 2 > cubaM.x0 - 300 && ccx - ck.larguraRec / 2 < cubaM.x1 + 300) aviso('Marmoraria: cooktop a menos de 30 cm da cuba. Por quê: respingo de água no fogo e falta de área de apoio; afaste os dois.');
        avisarBate('o cooktop (' + Math.round(ck.altura / 10) + ' cm sob o tampo)', bateEmbaixo('cooktop', ccx - ck.larguraRec / 2, ccx + ck.larguraRec / 2, ycR, ycR + ck.profRec, ck.altura + 10), ck.altura + 10);
      }
      (Array.isArray(p.acessorios) ? p.acessorios : []).forEach(function (ac) {
        var A = ACESSORIOS_BANCADA[ac && ac.tipo]; if (!A) return;
        var axc = isNum(+ac.x) && +ac.x > 0 ? +ac.x : L / 2, ayc = yp0 + Math.min(dP - A.d / 2 - 40, Math.max(A.d / 2 + 40, ac.tipo === 'lixeira' ? dP * 0.45 : dP - 90));
        recP.push({ tipo: ac.tipo, pts: circulo(axc - xP0, ayc - yp0, A.d / 2, 20) });
        leg(A.nome);
        avisarBate(A.nome.toLowerCase(), bateEmbaixo(ac.tipo, axc - A.d / 2, axc + A.d / 2, ayc - A.d / 2, ayc + A.d / 2, A.prof), A.prof);
      });
      // todo recorte precisa caber na pedra com sobra (pedra quebra se o recorte chega a menos de 3 a 4 cm da borda)
      var yMaxRec = dP - (+p.rodabancada > 0 ? eP : 0);
      recP.forEach(function (r0) {
        var xs = r0.pts.map(function (q) { return q[0]; }), ys = r0.pts.map(function (q) { return q[1]; });
        var nomeR = { cuba: 'o recorte da cuba', cooktop: 'o recorte do cooktop', torneira: 'o furo da torneira', valvula: 'o furo da válvula' }[r0.tipo] || ('o recorte (' + r0.tipo + ')');
        var x0r = Math.min.apply(null, xs), x1r = Math.max.apply(null, xs), y0r = Math.min.apply(null, ys), y1r = Math.max.apply(null, ys);
        if (x0r < 0 || x1r > wP || y0r < 0 || y1r > yMaxRec) erro('Marmoraria: ' + nomeR + ' sai da pedra. Por quê: a pedra tem ' + fmtCm(wP) + ' × ' + fmtCm(dP) + '; mude a posição, o modelo ou a profundidade do móvel.');
        else if (r0.tipo !== 'torneira' && r0.tipo !== 'valvula' && (x0r < 40 || x1r > wP - 40 || y0r < 30 || y1r > yMaxRec - 30)) aviso('Marmoraria: ' + nomeR + ' fica a menos de 3 a 4 cm da borda da pedra. Por quê: a faixa fina quebra no transporte ou na instalação; afaste o recorte da borda.');
      });
      var obsP = pedraInfo.nome + ' ' + eP + ' mm · borda ' + BORDAS_PEDRA[p.borda || 'reta'].toLowerCase() + (rP ? ' · cantos R' + Math.round(rP / 10) + ' cm' : '');
      var pedraPeca = fab.objeto({ nome: 'Pedra / bancada', grupo: 'pedra', mat: 'pedraSel', x: xP0, y: yp0, z: H, dx: wP, dy: dP, dz: eP,
        forma: rP ? { plano: 'xy', pts: retanguloArredondado(wP, dP, rP) } : null, obs: obsP });
      if (pedraPeca) { pedraPeca.recortesTampo = recP.map(function (r0) { return { tipo: r0.tipo, pts: r0.pts.map(function (q) { return [Math.round(q[0] * 10) / 10, Math.round(q[1] * 10) / 10]; }) }; }); pedraPeca.legenda = legP; pedraPeca.pedraCor = pedraInfo.cor; }
      // saia (meia-esquadria) e rodabancada
      if (p.borda === 'meia' && +p.saia > eP) {
        fab.objeto({ nome: 'Saia da bancada', grupo: 'pedra', mat: 'pedraSel', x: xP0, y: yp0, z: H + eP - p.saia, dx: wP, dy: eP, dz: p.saia - eP, obs: 'saia de ' + p.saia + ' mm, junta em meia-esquadria 45°' });
        if (yp0 + eP > frenteY0 - 2) erro('Marmoraria: a saia de ' + p.saia + ' mm encosta nas frentes. Por quê: o avanço frontal precisa ser maior que a espessura da pedra para as portas e gavetas abrirem.');
      }
      if (+p.rodabancada > 0) fab.objeto({ nome: 'Rodabancada', grupo: 'pedra', mat: 'pedraSel', x: xP0, y: D - eP, z: H + eP, dx: wP, dy: eP, dz: +p.rodabancada, obs: 'rodabancada de ' + p.rodabancada + ' mm' });
      R.marmoraria = { pedra: pedraInfo.nome, cor: pedraInfo.cor, espessura: eP, borda: BORDAS_PEDRA[p.borda || 'reta'], legenda: legP, recortes: recP.length, saia: p.borda === 'meia' ? p.saia : 0, rodabancada: +p.rodabancada || 0 };
    }
    var tampo = spec.pedra.ativa ? spec.pedra.espessura : 0;
    var bancada = H + tampo + (spec.base.tipo === 'suspenso' ? spec.elevacao : 0);
    if (tipo === 'balcao') {
      if (!spec.pedra.ativa && (H < 830 || H > 930)) aviso('Altura de ' + fmtCm(H) + ': a bancada pronta (com o tampo) costuma ficar entre 85 e 95 cm, conforme a estatura do usuário.');
      else if (spec.pedra.ativa && (bancada < 850 || bancada > 950)) aviso('Altura final da bancada: ' + fmtCm(bancada) + ' (o confortável fica entre 85 e 95 cm).');
    }
    if (tipo === 'gabinete' && spec.pedra.ativa && (bancada < 780 || bancada > 950)) aviso('Altura final do tampo do banheiro: ' + fmtCm(bancada) + ' (usual 80–92 cm).');
    if (tipo === 'balcao' && D < 500) aviso('Balcão com ' + fmtCm(D) + ' de profundidade (recomendado 55–60 cm). Por quê: cooktop, cuba e eletros de embutir pedem 55 cm ou mais, e a bancada fica estreita para trabalhar.');
    if (tipo === 'aereo') {
      if (D > 400) aviso('Aéreo com ' + fmtCm(D) + ' de profundidade (recomendado 30–35 cm). Por quê: acima de 40 cm a pessoa bate a cabeça ao usar a bancada e a luz do teto não chega nela.');
      if (spec.elevacao > 0 && spec.elevacao < 1400) aviso('Aéreo a ' + fmtCm(spec.elevacao) + ' do piso (recomendado 145–155 cm). Por quê: fica a menos de 50 cm de uma bancada de 90 cm, sem espaço para cafeteira, liquidificador e para trabalhar.');
    }
    if (tipo === 'roupeiro' && D < 550) aviso('Guarda-roupa com ' + fmtCm(D) + ' de profundidade (recomendado 60 cm). Por quê: o cabide tem uns 45 cm e a roupa precisa de folga para não amassar na porta.');
    if ((spec.ambiente === 'banheiro' || spec.ambiente === 'lavanderia' || spec.ambiente === 'cozinha') && fundoTipo === 'sobreposto' && cubaAtiva) dica('Área molhada: prefira fita de borda selada e MDF RU nos módulos próximos à água.');

    // mensagens de frentes / ferragens
    if (cont.portas || cont.basculantes) {
      if (embutida) info('Portas embutidas (internas à caixaria): dobradiça super curva, folga de ' + fr.folgaEmbutida + ' mm no contorno.');
      else {
        var partes = [];
        if (cont.dobradicas.reta) partes.push('reta (a porta cobre a lateral)');
        if (cont.dobradicas.curva) partes.push('curva (divide divisória/prateleira com outra frente)');
        info('Portas sobrepostas: dobradiça ' + partes.join(' e ') + '.');
      }
    }
    if (cont.gavetas) {
      info('Gavetas com corrediça ' + (spec.gavetas.corredica === 'oculta' ? 'oculta com amortecedor (5 mm de cada lado)' : 'telescópica (12,5 mm de cada lado)') + '.');
    }
    if (pux.tipo === 'cava') info('Puxador cava 45° usinada nas frentes' + (tipo === 'balcao' ? ' com travessa da cava atrás' : '') + ' (frentes de no mínimo 18 mm).');
    if (pux.tipo === 'toque') info('Abertura por toque: um fecho toque por porta/gaveta; dobradiças e corrediças sem amortecedor.');

    // peças que não cabem
    var longas = [];
    fab.lista.forEach(function (pc) {
      if (!pc.cortavel) return;
      var c = pc.corte;
      var cabe = (c.c <= usavelC && c.l <= usavelL) || (!pc.veio && c.c <= usavelL && c.l <= usavelC);
      pc.emenda = !cabe;
      if (!cabe && pc.nome.indexOf('Base') !== 0 && longas.indexOf(pc.nome) < 0) longas.push(pc.nome);
    });
    if (!spec.leve && fab.lista.length > 600) info('Móvel com ' + fab.lista.length + ' peças: para o SketchUp ficar leve, ligue o "modo leve" na aba Detalhes (ferragens simplificadas, mesmo detalhamento nas pranchas).');
    if (longas.length) aviso((longas.length === 1 ? longas[0] + ' também passa' : longas.join(', ') + ' também passam') + ' da chapa ' + fmtCm(spec.chapa.comprimento) + ' × ' + fmtCm(spec.chapa.largura) + ' — peças de chapa emendada.');
    // remove avisos repetidos idênticos
    var vistos = {};
    for (var ai = avisos.length - 1; ai >= 0; ai--) { var k = avisos[ai].nivel + avisos[ai].msg; if (vistos[k]) avisos.splice(ai, 1); else vistos[k] = 1; }

    // ================================================================
    // Ferragens (quantidades)
    // ================================================================
    var fer = [];
    if (R.marmoraria) {
      if (spec.cuba.ativa && CUBAS[spec.cuba.modelo]) fer.push({ item: CUBAS[spec.cuba.modelo].nome, qtd: 1, un: 'un' });
      if (spec.pedra.cooktop && spec.pedra.cooktop.ativo) fer.push({ item: (COOKTOPS[spec.pedra.cooktop.modelo] || COOKTOPS.c4).nome, qtd: 1, un: 'un' });
      (spec.pedra.acessorios || []).forEach(function (ac) { if (ACESSORIOS_BANCADA[ac.tipo]) fer.push({ item: ACESSORIOS_BANCADA[ac.tipo].nome, qtd: 1, un: 'un' }); });
    }
    if (spec.passaFio && spec.passaFio.ativo) {
      // passa-fio Ø60 no topo (ou na prateleira de cima), perto do fundo, em cada vão
      var dPf = clamp(+spec.passaFio.diametro || 60, 35, 80), nPf = 0;
      vaosM.forEach(function (vm) {
        var alvo = fab.lista.filter(function (p) { return /^Topo|^Tampo/.test(p.nome) && p.eixoEsp === 'z' && p.x <= (vm.il + vm.ir) / 2 && p.x + p.dx >= (vm.il + vm.ir) / 2 && !p.furo; })[0];
        if (!alvo) return;
        alvo.furo = { eixo: 'z', x: r1((vm.il + vm.ir) / 2 - alvo.x), y: r1(Math.max(dPf, alvo.dy - dPf)), d: dPf };
        alvo.obs = (alvo.obs ? alvo.obs + ' · ' : '') + 'passa-fio Ø' + dPf + ' mm';
        nPf++;
      });
      if (nPf) fer.push({ item: 'Passa-fio Ø' + dPf + ' mm com tampa', qtd: nPf, un: 'un' });
    }
    if (cont.pratDesl) fer.push({ item: 'Par de corrediças para prateleira deslizante', qtd: cont.pratDesl, un: 'par' });
    if (cont.pratVidro) fer.push({ item: 'Prateleira de vidro temperado 6 mm + 4 suportes', qtd: cont.pratVidro, un: 'un' });
    if (cont.cabBasc) fer.push({ item: 'Cabideiro basculante com amortecedor', qtd: cont.cabBasc, un: 'un' });
    if (cont.tabua) fer.push({ item: 'Tábua de passar retrátil (kit com corrediças)', qtd: cont.tabua, un: 'un' });
    if (cont.toalhas) fer.push({ item: 'Porta-toalhas de correr (corrediça superior + varões)', qtd: cont.toalhas, un: 'un' });
    if (cont.escamoteaveis) fer.push({ item: 'Kit de porta escamoteável (trilhos e articulação)', qtd: cont.escamoteaveis, un: 'kit' });
    if (cont.giratorios) fer.push({ item: 'Giratório de canto ' + cont.giratorios[0] + ' (2 bandejas + eixo)', qtd: cont.giratorios.length, un: 'kit' });
    if (cont.fundo9) info('Gavetas com 70 cm ou mais de largura: o fundo passa para 9 mm (' + cont.fundo9 + ' gaveta(s)), para não empenar com o peso.');
    if (cont.gavetas && spec.esp.frente < 18) aviso('Frentes com ' + spec.esp.frente + ' mm. Por quê: a frente da gaveta pede no mínimo 18 mm (segura o puxador e não empena); caixa com 15 mm e fundo com 6 mm.');
    if (cont.respiros && cont.respiros.length) {
      // chapa de baixo do nicho e fundo atrás do forno com o vão do respiro
      fab.lista.forEach(function (p) {
        cont.respiros.forEach(function (rs) {
          var cobre = p.x < rs.x1 && p.x + p.dx > rs.x0;
          if (cobre && p.grupo === 'fundo' && p.z < rs.z1 && p.z + p.dz > rs.z0) p.obs = (p.obs ? p.obs + ' · ' : '') + 'recorte atrás do forno (respiro): deixe 10 cm livres até a parede';
          if (cobre && /^Base|^Prateleira fixa|^Travessa/.test(p.nome) && Math.abs(p.z + p.dz - rs.z0) < T + 1) p.obs = (p.obs ? p.obs + ' · ' : '') + 'vão de 20 × 35 cm atrás (respiro do forno)';
        });
      });
      fer.push({ item: 'Grade de ventilação para respiro do forno (rodapé)', qtd: cont.respiros.length, un: 'un' });
      info('Forno de embutir: previsto o respiro (grade no rodapé, vão de 20 × 35 cm na chapa de baixo, atrás, e 10 cm livres no fundo). O ar quente precisa sair por cima: deixe a parte de cima do nicho aberta atrás.');
    }
    var amort = pux.tipo === 'toque' ? 'sem amortecedor' : 'com amortecedor';
    if (estilo === 'vidro') amort += ' para perfil de alumínio';
    var angTxt = Object.keys(cont.angulosDob || {}).filter(function (a) { return +a !== 110 && cont.angulosDob[a] > 0; });
    var nCanto = fab.lista.filter(function (p) { return p.nome === 'Espaçador do canto'; }).length;
    if (nCanto) fer.push({ item: 'Dobradiça 165° para porta de canto', qtd: nCanto * 2, un: 'un', obs: 'no lugar das comuns nessas portas' });
    if (angTxt.length) amort += ' (inclui ' + angTxt.map(function (a) { return cont.angulosDob[a] + ' de ' + a + '°'; }).join(' e ') + ' de abertura ampla)';
    if (!bibDob && cont.dobradicas.reta) fer.push({ item: 'Dobradiça reta 35 mm ' + amort, qtd: cont.dobradicas.reta, un: 'un' });
    if (!bibDob && cont.dobradicas.curva) fer.push({ item: 'Dobradiça curva 35 mm ' + amort, qtd: cont.dobradicas.curva, un: 'un' });
    if (!bibDob && cont.dobradicas.superCurva) fer.push({ item: 'Dobradiça super curva 35 mm ' + amort, qtd: cont.dobradicas.superCurva, un: 'un' });
    var nomeCorr = (spec.gavetas.corredica === 'oculta' ? 'Corrediça oculta' : 'Corrediça telescópica') + (bibCorr ? ' ' + bibCorr.nome + (bibCorr.marca ? ' (' + bibCorr.marca + ')' : '') : '');
    if (bibDob) fer.push({ item: 'Dobradiça ' + bibDob.nome + (bibDob.marca ? ' (' + bibDob.marca + ')' : '') + ' — da biblioteca', qtd: cont.dobradicas.reta + cont.dobradicas.curva + cont.dobradicas.superCurva, un: 'un', obs: 'reta/curva conforme a montagem' });
    Object.keys(cont.corredicas).map(Number).sort(function (a, b) { return a - b; }).forEach(function (len) {
      fer.push({ item: nomeCorr + ' ' + len + ' mm (par)', qtd: cont.corredicas[len], un: 'par' });
    });
    Object.keys(cont.vidrosCorrer || {}).forEach(function (nv) { fer.push({ item: nv + ' para folha de correr', qtd: r1(cont.vidrosCorrer[nv] * 100) / 100, un: 'm²' }); });
    if (cont.perfilCorrerMm) fer.push({ item: 'Perfil de alumínio para folha de correr de vidro', qtd: r1(cont.perfilCorrerMm / 1000), un: 'm' });
    (cont.coifas || []).forEach(function (cf) { fer.push({ item: cf.dep ? 'Depurador embutido ' + Math.round(cf.w) + ' mm (recirculação, conforme fabricante)' : 'Coifa embutida ' + Math.round(cf.w) + ' mm + duto Ø' + cf.duto + ' mm (conforme fabricante)', qtd: 1, un: 'cj' }); });
    (cont.kitsCorrer || []).forEach(function (kc) {
      fer.push({ item: (kc.bib ? 'Kit ' + kc.bib.nome : 'Kit porta de correr (trilho superior duplo com roldanas, guia inferior, batentes)') + ' · ' + kc.folhas + ' folhas · ' + r1(kc.larg / 1000) + ' m', qtd: 1, un: 'cj' });
    });
    if (cont.sapDesl) fer.push({ item: 'Par de corrediças telescópicas para sapateira deslizante', qtd: cont.sapDesl, un: 'par' });
    if (cont.calceiros) fer.push({ item: 'Calceiro deslizante aramado com corrediças', qtd: cont.calceiros, un: 'un' });
    if (cont.tulhas) fer.push({ item: 'Kit tulha: par de dobradiças de base + braço limitador + cesto aramado', qtd: cont.tulhas, un: 'kit' });
    if (cont.pistoes) fer.push({ item: 'Pistão a gás para basculante', qtd: cont.pistoes, un: 'un' });
    if (cont.lixeiras.length) fer.push({ item: 'Lixeira embutida de extração (' + cont.lixeiras.map(function (l) { return l + ' L'; }).join(' + ') + ', tampa basculante)', qtd: 1, un: 'cj' });
    if (cont.bibAramados) { var contA = {}; cont.bibAramados.forEach(function (n) { contA[n] = (contA[n] || 0) + 1; }); Object.keys(contA).forEach(function (n) { fer.push({ item: n, qtd: contA[n], un: 'cj' }); }); }
    if (cont.temperos) fer.push({ item: 'Porta-temperos aramado cromado', qtd: cont.temperos, un: 'cj' });
    if (cont.fruteiras) fer.push({ item: 'Fruteira aramada de correr', qtd: cont.fruteiras, un: 'cj' });
    if (cont.puxadores) {
      if (pux.tipo === 'meu') fer.push({ item: 'Puxador ' + pux.bib.nome + (pux.bib.marca ? ' (' + pux.bib.marca + ')' : ''), qtd: cont.puxadores, un: 'un' });
      else if (pux.tipo === 'alca') fer.push({ item: 'Puxador alça ' + pux.comprimento + ' mm', qtd: cont.puxadores, un: 'un' });
      else if (pux.tipo === 'barra') fer.push({ item: 'Puxador barra longa', qtd: cont.puxadores, un: 'un' });
      else if (pux.tipo === 'botao') fer.push({ item: 'Puxador botão', qtd: cont.puxadores, un: 'un' });
      else if (pux.tipo === 'testeira') fer.push({ item: 'Perfil puxador 45° (testeira) em alumínio', qtd: r1(cont.puxadorPerfilMm / 1000), un: 'm' });
      else if (pux.tipo === 'perfil') fer.push({ item: 'Perfil puxador de alumínio', qtd: r1(cont.puxadorPerfilMm / 1000), un: 'm' });
      else if (pux.tipo === 'passante') fer.push({ item: 'Frentes passantes ' + pux.passa + ' mm (sem puxador)', qtd: cont.puxadores, un: 'frente' });
      else if (pux.tipo === 'cava') fer.push({ item: 'Usinagem cava 45° nas frentes', qtd: cont.puxadores, un: 'frente' });
    }
    if (pux.tipo === 'toque') fer.push({ item: 'Fecho toque (push)', qtd: cont.portas + cont.gavetas + cont.basculantes, un: 'un' });
    if (cont.prateleirasMoveis) fer.push({ item: 'Suporte de prateleira (pino)', qtd: cont.prateleirasMoveis * 4, un: 'un' });
    if (cont.cabideiroMm) { fer.push({ item: 'Tubo cabideiro oblongo', qtd: r1(cont.cabideiroMm / 1000), un: 'm' }); fer.push({ item: 'Suporte de tubo cabideiro', qtd: cont.suportesCabideiro, un: 'un' }); }
    if (cont.vidroM2) { fer.push({ item: 'Perfil de alumínio para porta de vidro', qtd: r1(cont.perfilVidroMm / 1000), un: 'm' }); fer.push({ item: VIDROS[vidroTipo].nome, qtd: r1(cont.vidroM2 * 100) / 100, un: 'm²' }); }
    if (cont.telaM2) fer.push({ item: 'Tela ' + telaInfo.nome.toLowerCase() + ' (com 8 mm de sobra para o rebaixo) + baguete/grampos', qtd: r1(cont.telaM2 * 100) / 100, un: 'm²' });
    if (cont.fechaduras) fer.push({ item: 'Fechadura de cilindro para móvel', qtd: cont.fechaduras, un: 'un' });
    if (cont.almofadas) fer.push({ item: 'Usinagem de almofadas (rebaixo 4 mm, CNC)', qtd: cont.almofadas, un: 'almofadas' });
    if (cont.bordaArco) info('Frentes com borda em arco (raio ' + fmtCm(raioFrente) + '): os cantos são recortados na CNC e a fita de borda precisa ser flexível.');
    if (cont.canelado) fer.push({ item: 'Usinagem canelada ' + (CANELADOS[ripa.canelado] || CANELADOS.roma).nome + ' (CNC) nas frentes', qtd: cont.canelado, un: 'frentes' });
    if (cont.furosMux) fer.push({ item: 'Muxarabi em chapa furada (CNC): furos ' + (ripa.furo === 'redondo' ? 'redondos' : 'quadrados') + ' de ' + clamp(ripa.espaco, 8, 120) + ' mm', qtd: cont.furosMux, un: 'furos' });
    if (cont.ripas) fer.push({ item: 'Ripas ' + ripa.largura + ' × ' + (ripa.modelo === 'sobre' ? ripa.espessura : Math.min(ripa.espessura, Tf)) + ' mm' + (ripa.modelo === 'muxarabi' ? (ripa.muxarabi === 'sobreposto' ? ' (muxarabi sobreposto)' : ' (muxarabi, meia-madeira)') : (ripa.modelo === 'vazado' ? ' (ripado vazado, no quadro)' : ' coladas nas frentes')) + ', espaço ' + ripa.espaco + ' mm' + (ripa.perfil !== 'reto' ? ', perfil ' + RIPA_PERFIS[ripa.perfil] : ''), qtd: cont.ripas, un: 'un' });
    if (cont.ledMm) { var mLed = r1(cont.ledMm / 1000); fer.push({ item: 'Fita de LED ' + led.temperatura + 'K 12 V + perfil de alumínio ' + led.tipo + ' com difusor leitoso', qtd: mLed, un: 'm' }); fer.push({ item: 'Fonte (driver) 12 V ' + Math.max(30, Math.ceil(mLed * 9.6 * 1.25 / 10) * 10) + ' W', qtd: 1, un: 'un' }); }
    if (cont.espelhoM2) fer.push({ item: 'Espelho 4 mm lapidado (recorte em arco)', qtd: r1(cont.espelhoM2 * 100) / 100, un: 'm²' });
    if (nPes) fer.push({ item: 'Pé regulável plástico + clipe de rodapé', qtd: nPes, un: 'un' });
    if (spec.topo === 'travessas' && (tipo === 'balcao' || tipo === 'gabinete')) fer.push({ item: 'Cantoneira para fixação do tampo', qtd: Math.max(4, (divs.length + 2) * 2), un: 'un' });
    if (bt === 'suspenso') fer.push({ item: 'Suporte oculto / cantoneira de parede', qtd: Math.max(2, divs.length + 2), un: 'un' });
    var nCx = fab.lista.filter(function (p) { return p.grupo === 'caixa' || p.grupo === 'rodape'; }).length;
    fer.push({ item: 'Parafuso 4,0 × 40 mm (estimativa)', qtd: Math.ceil(nCx * 6 / 10) * 10, un: 'un' });
    R.ferragens = fer;

    // conferência: puxador saliente de uma frente não pode encostar no da frente vizinha
    conflitosPuxadores(fab.lista).forEach(function (c) {
      aviso((c.colA === c.colB ? 'Coluna ' + c.colA : 'Colunas ' + c.colA + ' e ' + c.colB) + ': puxadores de frentes vizinhas ' + (c.vao <= 0 ? 'se encostam' : 'a só ' + fmtNum(c.vao / 10, 1) + ' cm um do outro') + '. Por quê: prensa o dedo e um bate no outro ao abrir. Use puxador menor, mude a posição ou troque por cava ou perfil.', null);
    });

    return fim();

    function fim() {
      var pecas = fab.lista;
      var frentesP = pecas.filter(function (p) { return p.grupo === 'frente' && p.meta; });
      var nErros = avisos.filter(function (a) { return a.nivel === 'erro'; }).length;
      R.ok = nErros === 0;
      R.resumo = {
        frentes: 1,
        vaos: R.vaos.length || spec.colunas.length,
        colunas: spec.colunas.length,
        basculantes: frentesP.filter(function (p) { return p.meta.tipo === 'basculante'; }).length,
        gavetas: frentesP.filter(function (p) { return p.meta.tipo === 'gaveta'; }).length + pecas.filter(function (p) { return p.nome === 'Frente gaveta interna'; }).length, // inclui as internas (atrás das portas)
        portas: frentesP.filter(function (p) { return p.meta.tipo === 'porta' || p.meta.tipo === 'correr'; }).length,
        especiais: frentesP.filter(function (p) { return /temperos|lixeira|fruteira/.test(p.meta.tipo); }).length,
        pecas: pecas.filter(function (p) { return p.cortavel; }).length,
        erros: nErros,
        avisos: avisos.filter(function (a) { return a.nivel === 'aviso'; }).length,
        infos: avisos.filter(function (a) { return a.nivel === 'info'; }).length,
        dicas: avisos.filter(function (a) { return a.nivel === 'dica'; }).length,
        frenteMm: L
      };
      var ord = { erro: 0, aviso: 1, info: 2, dica: 3 };
      avisos.sort(function (a, b) { return ord[a.nivel] - ord[b.nivel]; });
      return R;
    }
  }

  // ------------------------------------------------------------------
  // Lista de peças / totais / CSV
  // ------------------------------------------------------------------
  function nomeMaterial(materiais, k) {
    var m = materiais[k] || MATERIAIS_FIXOS[k];
    if (!m) return k;
    return (m.marca && m.marca !== 'Genérico' ? m.marca + ' · ' : '') + m.nome;
  }

  function listaDePecas(pecas, materiais) {
    var grupos = {};
    pecas.forEach(function (p) {
      if (!p.cortavel || !p.corte) return;
      var mn = nomeMaterial(materiais, p.mat);
      var k = [mn, p.corte.e, p.corte.c, p.corte.l, p.fitaC, p.fitaL, p.nome, p.forma ? 'f' : ''].join('|');
      if (!grupos[k]) grupos[k] = { nome: p.nome, mat: p.mat, material: mn, qtd: 0, c: p.corte.c, l: p.corte.l, e: p.corte.e, fitaC: p.fitaC, fitaL: p.fitaL, veio: p.veio, obs: [] };
      grupos[k].qtd++;
      var o = p.obs;
      if (o && /^(Gaveta|Gavetão)( interna)? \d/.test(o)) o = '';
      if (o && /^De abrir/.test(o)) o = o.replace(/ \(\d+ un\)/, '');
      if (o && grupos[k].obs.indexOf(o) < 0 && grupos[k].obs.length < 2) grupos[k].obs.push(o);
    });
    var linhas = Object.keys(grupos).map(function (k) { var x = grupos[k]; x.obs = x.obs.join('; '); return x; });
    var ordem = ['frente', 'caixa', 'caixaInterna', 'gaveta', 'fundo', 'fundoGaveta'];
    linhas.sort(function (a, b) {
      if (a.e !== b.e) return b.e - a.e;
      var ma = ordem.indexOf(a.mat), mb = ordem.indexOf(b.mat);
      if (ma !== mb) return ma - mb;
      if (b.c !== a.c) return b.c - a.c;
      return b.l - a.l;
    });
    linhas.forEach(function (l, i) { l.n = i + 1; });
    return linhas;
  }

  // por espessura; com os materiais, separa também por material (cada padrão é uma chapa diferente)
  function estimativaChapas(pecas, chapa, materiais) {
    var grupos = {};
    pecas.forEach(function (p) {
      if (!p.cortavel || !p.corte) return;
      var e = p.corte.e, mn = materiais ? nomeMaterial(materiais, p.mat) : '';
      var k = mn + '|' + e;
      if (!grupos[k]) grupos[k] = { esp: e, material: mn, area: 0 };
      grupos[k].area += p.corte.c * p.corte.l / 1e6;
    });
    var areaChapa = chapa.comprimento * chapa.largura / 1e6;
    return Object.keys(grupos).map(function (k) { return grupos[k]; }).sort(function (a, b) { return b.esp - a.esp || (a.material < b.material ? -1 : 1); }).map(function (g) {
      var o = { esp: g.esp, area: g.area, chapas: Math.ceil(g.area / (areaChapa * 0.8)) };
      if (materiais) o.material = g.material;
      return o;
    });
  }

  // ---------------- orçamento (preços editáveis; valores de partida aproximados, em R$)
  var PRECOS_PADRAO = {
    chapa: { 18: 420, 15: 360, 25: 560, 6: 150, 9: 190, 3: 90 }, // por chapa 2,75 × 1,85
    fitaM: 2.8, maoChapa: 260, margem: 30,
    itens: [['dobradi', 14], ['corrediça|corredica', 70], ['puxador|perfil', 28], ['pistão|pistao|articulador', 45], ['porta-temperos|lixeira|fruteira|tulha|calceiro|giratório|cabideiro basculante|tábua', 280],
      ['cuba', 450], ['cooktop', 1200], ['fita de led|perfil de led|led', 55], ['vidro|espelho', 260], ['pé|pes ', 9], ['trilho|kit', 220], ['fechadura', 35], ['passa-fio', 18]]
  };
  function precoItem(nome, precos) {
    var n = String(nome).toLowerCase(), lista = (precos && precos.itens) || PRECOS_PADRAO.itens;
    for (var i = 0; i < lista.length; i++) if (new RegExp(lista[i][0]).test(n)) return +lista[i][1] || 0;
    return 0;
  }
  function orcamento(M, precos) {
    precos = deepMerge(clone(PRECOS_PADRAO), precos || {});
    var linhas = [], chapas = 0;
    estimativaChapas(M.pecas, M.spec.chapa, M.spec.materiais).forEach(function (c) {
      var pu = +(precos.chapa[c.esp] || precos.chapa[18]);
      chapas += c.chapas;
      linhas.push({ grupo: 'chapas', item: 'Chapa ' + (c.material ? c.material + ' ' : '') + c.esp + ' mm (' + String(Math.round(c.area * 10) / 10).replace('.', ',') + ' m²)', qtd: c.chapas, un: 'chapa', pu: pu, total: pu * c.chapas });
    });
    var fita = totaisMateriais(M.pecas, M.spec.materiais).reduce(function (t, x) { return t + x.fitaMm; }, 0) / 1000;
    if (fita > 0) linhas.push({ grupo: 'chapas', item: 'Fita de borda', qtd: Math.ceil(fita * 1.1), un: 'm', pu: +precos.fitaM, total: Math.ceil(fita * 1.1) * precos.fitaM });
    (M.ferragens || []).forEach(function (f) {
      var pu = precoItem(f.item, precos), q = +f.qtd || 0;
      if (f.un === 'm' || f.un === 'mm') q = f.un === 'mm' ? Math.ceil(q / 1000) : q;
      linhas.push({ grupo: 'ferragens', item: f.item, qtd: q, un: f.un === 'mm' ? 'm' : f.un, pu: pu, total: pu * q });
    });
    var mat = linhas.reduce(function (t, l) { return t + l.total; }, 0);
    var mao = chapas * precos.maoChapa;
    var sub = mat + mao, margem = sub * (+precos.margem || 0) / 100;
    return { linhas: linhas, materiais: mat, maoDeObra: mao, chapas: chapas, margem: margem, total: sub + margem, precos: precos };
  }
  // lista de corte para plano de corte / CNC (Corte Certo, Promob, planilha): uma linha por peça igual
  function csvCorte(M, formato) {
    var L = listaDePecas(M.pecas, M.spec.materiais), sep = ';';
    function q(v) { var s = String(v === null || v === undefined ? '' : v); return /[;"\n]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s; }
    var out;
    if (formato === 'cortecerto') {
      out = [['Quantidade', 'Comprimento', 'Largura', 'Descrição', 'Material', 'Espessura', 'Veio', 'Fita C1', 'Fita C2', 'Fita L1', 'Fita L2'].join(sep)];
      L.forEach(function (l) { out.push([l.qtd, Math.round(l.c), Math.round(l.l), l.nome, l.material, l.e, l.veio ? 1 : 0, l.fitaC >= 1 ? 1 : 0, l.fitaC >= 2 ? 1 : 0, l.fitaL >= 1 ? 1 : 0, l.fitaL >= 2 ? 1 : 0].map(q).join(sep)); });
    } else {
      out = [['Peça', 'Qtd', 'Comprimento (mm)', 'Largura (mm)', 'Espessura (mm)', 'Material', 'Veio', 'Fita comp. (lados)', 'Fita larg. (lados)', 'Usinagem / observações', 'Módulo'].join(sep)];
      L.forEach(function (l) { out.push([l.nome, l.qtd, Math.round(l.c * 10) / 10, Math.round(l.l * 10) / 10, l.e, l.material, l.veio ? 'sim' : 'não', l.fitaC, l.fitaL, l.obs, M.spec.codigo || ''].map(q).join(sep)); });
    }
    return '\ufeff' + out.join('\r\n');
  }

  function totaisMateriais(pecas, materiais) {
    var t = {};
    pecas.forEach(function (p) {
      if (!p.cortavel || !p.corte) return;
      var mn = nomeMaterial(materiais, p.mat);
      var key = mn + '|' + p.corte.e;
      if (!t[key]) t[key] = { mat: p.mat, material: mn, esp: p.corte.e, area: 0, fitaMm: 0, pecas: 0 };
      t[key].area += p.corte.c * p.corte.l / 1e6;
      t[key].fitaMm += p.fitaC * p.corte.c + p.fitaL * p.corte.l;
      t[key].pecas++;
    });
    return Object.keys(t).map(function (k) { return t[k]; });
  }

  function csvLista(linhas, sep) {
    sep = sep || ';';
    var cab = ['Nº', 'Peça', 'Qtd', 'Comprimento (mm)', 'Largura (mm)', 'Espessura (mm)', 'Material', 'Veio', 'Fita comp. (lados)', 'Fita larg. (lados)', 'Observações'];
    function esc(v) {
      var s = String(v === null || v === undefined ? '' : v);
      if (typeof v === 'number') s = s.replace('.', ',');
      if (s.indexOf(sep) >= 0 || s.indexOf('"') >= 0 || s.indexOf('\n') >= 0) s = '"' + s.replace(/"/g, '""') + '"';
      return s;
    }
    var out = [cab.join(sep)];
    linhas.forEach(function (l) { out.push([l.n, l.nome, l.qtd, l.c, l.l, l.e, l.material, l.veio ? 'Sim' : 'Não', l.fitaC, l.fitaL, l.obs].map(esc).join(sep)); });
    return out.join('\r\n');
  }

  // Verificações por ambiente e checklist de entrega
  var VERIFICACOES = {
    cozinha: { titulo: 'Gordura, calor, vapor, respingos e cargas concentradas', itens: [
      'Talheres: frente de 120–200 mm; panelas: profundidade útil 500–550 mm',
      'Lava-louças aberta, acesso ao gás e às válvulas, calor e vapor do forno e do cooktop',
      'Sob a pia: fundo removível ou sem fundo, com travamento; reservar sifão, registros, cuba e lixeira',
      'Forno, cooktop e geladeira: nicho, respiro e isolamento conforme o manual do modelo'] },
    banheiro: { titulo: 'Umidade, vapor e respingos', itens: [
      'MDF RU em caixaria e frentes; fitas de borda seladas (PVC/ABS) e furos vedados',
      'Sob a cuba: espaço livre para sifão e registros; fundo removível ou sem fundo',
      'Gabinete suspenso: altura livre do piso 15–30 cm facilita a limpeza; fixação reforçada',
      'Tampo final entre 80 e 92 cm; puxadores sem quinas na altura do quadril'] },
    lavanderia: { titulo: 'Água, produtos químicos e vibração', itens: [
      'Nicho de máquina com folga ≥ 2 cm nas laterais e ventilação traseira',
      'Tanque/cuba: sifão, registros e ralo acessíveis',
      'Prateleiras para produtos de limpeza com borda/fita selada',
      'Secadora: duto de exaustão e tomada exclusiva conforme manual'] },
    seco: { titulo: 'Uso e conforto', itens: [
      'Prateleiras de livros: vão livre ≤ 80 cm em MDF 18 mm',
      'Cabideiro: profundidade ≥ 55 cm; altura livre 100–150 cm conforme uso',
      'Gavetas de roupas: altura interna 12–20 cm',
      'Tomadas e iluminação de LED previstas antes da montagem'] }
  };
  var CHECKLIST = [
    ['Levantamento', 'Paredes, esquadro, piso acabado, teto, pontos elétricos/hidráulicos/gás, equipamentos e estrutura de apoio.'],
    ['Desenhos', 'Planta, elevações externa e interna, cortes críticos, detalhes de união, apoio, bordas, abertura, recorte e tamponamento.'],
    ['Lista de peças', 'ID, quantidade, medidas, espessura, substrato, padrão das faces, veio, bordas, usinagem e revisão.'],
    ['Memorial', 'Marca e código de materiais e ferragens, montagem conforme fichas, equipamentos e responsabilidades de instalação.'],
    ['Conferência final', 'Abertura e extração, folgas, acesso técnico, estabilidade, limpeza, exposição à água e instalações.']
  ];

  return {
    TIPOS: TIPOS, AMBIENTES: AMBIENTES, TIPOS_SECAO: TIPOS_SECAO, TIPOS_ITEM_GAVETA: TIPOS_ITEM_GAVETA,
    PUXADORES: PUXADORES, RECORTES: RECORTES, PEDRAS: PEDRAS, CUBAS: CUBAS, COOKTOPS: COOKTOPS, BORDAS_PEDRA: BORDAS_PEDRA, ACESSORIOS_BANCADA: ACESSORIOS_BANCADA, GRADES_ALMOFADA: GRADES_ALMOFADA, USOS_GAVETA: USOS_GAVETA, COMPOSICOES: COMPOSICOES, COMODOS: COMODOS, comodoDoTipo: comodoDoTipo, ESTILOS_FRENTE: ESTILOS_FRENTE, RIPA_PRONTAS: RIPA_PRONTAS, CANELADOS: CANELADOS, perfilCanelado: perfilCanelado, RIPA_PERFIS: RIPA_PERFIS, SECOES_POR_TIPO: SECOES_POR_TIPO, ELETROS_VAO: ELETROS_VAO, MODULOS_INTERNOS: MODULOS_INTERNOS, USOS_CABIDEIRO: USOS_CABIDEIRO, REC_INTERNO: REC_INTERNO, INTERNOS_PRONTOS: INTERNOS_PRONTOS, VIDROS: VIDROS, TELAS: TELAS, TEMP_LED: TEMP_LED, CORREDICAS: CORREDICAS,
    MATERIAIS_PADRAO: MATERIAIS_PADRAO, MATERIAIS_FIXOS: MATERIAIS_FIXOS,
    VERIFICACOES: VERIFICACOES, CHECKLIST: CHECKLIST,
    specPadrao: specPadrao, aplicarTipo: aplicarTipo, normalizar: normalizar,
    autoColunas: autoColunas, composicao: composicao, novaColuna: novaColuna, novaSecao: novaSecao, itensGaveta: itensGaveta,
    calcular: calcular, listaDePecas: listaDePecas, estimativaChapas: estimativaChapas,
    totaisMateriais: totaisMateriais, orcamento: orcamento, csvCorte: csvCorte, PRECOS_PADRAO: PRECOS_PADRAO, csvLista: csvLista, nomeMaterial: nomeMaterial, nDobradicas: nDobradicas,
    REGRAS_PADRAO: REGRAS_PADRAO, definirRegras: definirRegras, regrasFerragens: regrasFerragens, conferirDobradicas: conferirDobradicas, conferirCorredicas: conferirCorredicas, puxadorDoTipo: puxadorDoTipo, conflitosPuxadores: conflitosPuxadores, conferirPuxadores: conferirPuxadores,
    fmt: { num: fmtNum, m: fmtM, cm: fmtCm, mm: fmtMm },
    util: { clone: clone, deepMerge: deepMerge }
  };
});
