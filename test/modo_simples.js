// modo simples: 5 passos, projetos prontos, cozinha inteira, orçamento e caderno sem erro
const { chromium } = require('playwright');
const path = require('path');
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1400, height: 880 } });
  const erros = []; p.on('pageerror', (e) => erros.push(e.message));
  await p.addInitScript(() => { window.__semInicio = true; localStorage.clear(); localStorage.setItem('marce-guia-visto', '1'); });
  await p.goto('file://' + path.resolve(__dirname, '../src/marce/ui/index.html')); await p.waitForTimeout(300);
  const passos = await p.evaluate(() => Array.from(document.querySelectorAll('#abas .trilho-etapas .etapa')).length);
  if (passos !== 5) throw new Error('modo simples deveria ter 5 passos: ' + passos);
  for (let k = 0; k < 12; k++) await p.click('[data-act="pronto:' + k + '"]', { timeout: 3000 });
  for (const a of ['s_montar', 's_marm', 's_acab', 's_entregar']) await p.click('[data-act="aba:' + a + '"]');
  const total = await p.evaluate(() => document.querySelector('.orc-total b').textContent);
  if (!/R\$ \d/.test(total)) throw new Error('orçamento sem total');
  await p.click('[data-act="aba:s_movel"]'); await p.click('[data-act="ambiente"]');
  for (const f of ['reta', 'U', 'L']) await p.click('[data-ambp="formato:' + f + '"]');
  await p.click('[data-amb-gerar]');
  const n = await p.evaluate(() => window.App.__st().web.moveis.length);
  if (n < 4) throw new Error('cozinha inteira com poucos móveis: ' + n);
  await p.click('[data-act="aba:s_entregar"]'); await p.click('[data-act="caderno"]'); await p.waitForTimeout(800);
  const folhas = await p.evaluate(() => document.querySelectorAll('#caderno-tela section.folha').length);
  if (folhas < 6) throw new Error('caderno com poucas folhas: ' + folhas);
  if (erros.length) throw new Error(erros.join(' | '));
  console.log('modo simples: ok · ' + n + ' móveis · ' + folhas + ' folhas no caderno');
  await b.close();
})().catch((e) => { console.error(e.message); process.exit(1); });
