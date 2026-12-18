// Gera os ícones da barra de ferramentas da planê.mob (SVG + PNG 24/32 px)
// O principal (planê.mob) é o único colorido: azulejo azul com o m rosé da planê. Os atalhos são só traço
// fino e neutro, desenhados na grade de 24 px, cada um mostrando a coisa de verdade.
// Uso: node tools/gerar_icones.js
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const DIR = path.join(__dirname, '..', 'src', 'marce', 'icons');
fs.mkdirSync(DIR, { recursive: true });

const AZUL = '#3e4b57';
const TRACO = '#2f3a44';
const ROSE = '#e3c1b8';
const LACO = 'M17 79C18 62 18 46 21 38C25 27 37 27 41 38C44 47 44 62 43 71C42 80 35 82 34 75C33 66 43 40 52 32C60 25 71 28 73 40C75 52 74 65 75 74C76 83 83 85 89 77';
const svg = (inner) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="${TRACO}" stroke-width="1.12" stroke-linecap="round" stroke-linejoin="round"><g transform="translate(2.4 2.4) scale(.8)">${inner.replace(/fill="#fff"/g, 'fill="none"')}</g></svg>`;

const ICONES = {
  // principal: abre a planê.mob (móveis, ferramentas, conta)
  novo: `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill="${AZUL}"/><g transform="translate(2.4 2.1) scale(.19)"><path d="${LACO}" fill="none" stroke="${ROSE}" stroke-width="6.5" stroke-linecap="round" stroke-linejoin="round"/></g></svg>`,
  // editar móvel: armário com lápis
  editar: svg('<rect x="2.5" y="4" width="12" height="16" rx="1"/><path d="M8.5 4v16M7 11.2v1.6M10 11.2v1.6M2.5 18h12"/><path d="M14 20.5l.7-2.8 5.6-5.6a1.3 1.3 0 0 1 1.9 1.9l-5.6 5.6z" fill="#fff"/><path d="M19.4 13l1.9 1.9"/>'),
  // abrir/fechar: armário com a porta aberta
  abrir: svg('<rect x="3" y="3" width="11" height="18" rx=".8"/><path d="M3 10h11M3 15.5h11"/><path d="M14 3l6 2.4v17.2L14 21z"/><path d="M18.2 12.4v1.8"/>'),
  // relatório: prancha com o desenho do móvel e a cota
  relatorio: svg('<path d="M5 2.5h9.5l4 4v15H5z"/><path d="M14.5 2.5v4h4"/><rect x="8" y="9.5" width="7.5" height="6" rx=".4"/><path d="M11.75 9.5v6M8 18.6h7.5M8 17.8v1.6M15.5 17.8v1.6"/>'),
  // furo no tampo: pedra com o recorte, cuba embaixo e torneira atrás
  cuba: svg('<path d="M2 12.5h5M17 12.5h5M2 15h5M17 15h5M7 12.5V15M17 12.5V15"/><path d="M7.8 15v2.7a2.3 2.3 0 0 0 2.3 2.3h3.8a2.3 2.3 0 0 0 2.3-2.3V15"/><path d="M12 12.5V6.2A2.2 2.2 0 0 1 14.2 4h.6a2.2 2.2 0 0 1 2.2 2.2V7.5"/><path d="M10.5 12.5h3"/>'),
  // rodapé: canto de parede com a faixa do rodapé no pé
  rodape: svg('<path d="M5 3v17h16"/><path d="M5 20v-7.5h2.8a1.7 1.7 0 0 1 1.7 1.7V20"/><path d="M11.5 15.2H21M11.5 17.6H21" stroke-width=".9" opacity=".6"/>'),
  // detalhamento: o M01 saindo do M00 (folha da frente com o móvel)
  detalhar: svg('<path d="M9 2.5h7.5l3.5 3.5v10.5"/><path d="M4 6.5h8.5l3 3v12H4z"/><path d="M12.5 6.5v3h3"/><rect x="6.5" y="12.5" width="6.5" height="6.5" rx=".4"/><path d="M9.75 12.5v6.5"/>'),
  // atualizar
  atualizar: svg('<path d="M19.2 9A7.6 7.6 0 1 0 19.6 15"/><path d="M19.6 4.2V9h-4.8"/>')
};

(async () => {
  const b = await chromium.launch();
  const p = await b.newPage();
  for (const [nome, s] of Object.entries(ICONES)) {
    fs.writeFileSync(path.join(DIR, nome + '.svg'), s);
    for (const px of [24, 32]) {
      await p.setViewportSize({ width: px, height: px });
      await p.setContent(`<html><body style="margin:0;background:transparent">${s.replace('<svg ', `<svg width="${px}" height="${px}" `)}</body></html>`);
      await p.screenshot({ path: path.join(DIR, `${nome}${px === 24 ? '' : '_32'}.png`), omitBackground: true });
    }
  }
  // folha de visualização: como fica na barra do SketchUp (32 px) e ampliado
  const ordem = ['novo', '|', 'editar', 'abrir', 'relatorio', 'cuba', 'rodape', 'detalhar', '|', 'atualizar'];
  const barra = (px) => ordem.map((n) => n === '|' ? `<i style="width:1px;height:${px}px;background:#c9c4bf;margin:0 4px"></i>` : ICONES[n].replace('<svg ', `<svg width="${px}" height="${px}" `)).join('');
  const out = process.argv[2] || path.join(__dirname, 'icones-preview.png');
  await p.setViewportSize({ width: 760, height: 250 });
  await p.setContent(`<html><body style="margin:0;padding:22px;background:#f0f0f0;font:12px sans-serif;color:#555">
    <div style="display:flex;gap:4px;align-items:center;background:#fafafa;border:1px solid #ddd;padding:5px 8px;width:max-content">${barra(24)}</div>
    <div style="display:flex;gap:12px;align-items:center;margin-top:26px">${barra(64)}</div></body></html>`);
  await p.screenshot({ path: out });
  await b.close();
  console.log('ícones gerados em', DIR);
})();
