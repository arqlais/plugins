#!/usr/bin/env node
// Gera dist/marce.rbz e versao.json (lido pelo botão "Atualizar planê.mob").
// Só precisa do Node (funciona no Windows sem Python nem zip).
// Para lançar uma versão: troque VERSAO em src/marce/versao.rb, escreva as
// novidades no topo do CHANGELOG.md, rode `npm run empacotar`, faça commit e push.
'use strict';
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const crypto = require('crypto');

const raiz = path.resolve(__dirname, '..');
const src = path.join(raiz, 'src');
const dist = path.join(raiz, 'dist');
const saida = path.join(dist, 'marce.rbz');
fs.mkdirSync(dist, { recursive: true });
fs.rmSync(saida, { force: true });

// CHANGELOG → lista de versões com notas
const versoes = [];
let atual = null;
for (const linha of fs.readFileSync(path.join(raiz, 'CHANGELOG.md'), 'utf8').split(/\r?\n/)) {
  if (linha.startsWith('## ')) { atual = { versao: linha.slice(3).trim(), notas: [] }; versoes.push(atual); }
  else if (atual && linha.startsWith('- ')) atual.notas.push(linha.slice(2).trim());
}
// novidades.json (todas as versões) vai dentro do pacote
fs.writeFileSync(path.join(src, 'marce', 'novidades.json'), JSON.stringify(versoes, null, 2), 'utf8');

// arquivos do pacote: marce.rb + pasta marce (sem _* e .DS_Store), em ordem estável
const arquivos = ['marce.rb'];
(function andar(rel) {
  for (const nome of fs.readdirSync(path.join(src, rel)).sort()) {
    if (nome.startsWith('_') || nome === '.DS_Store') continue;
    const r = rel + '/' + nome;
    if (fs.statSync(path.join(src, r)).isDirectory()) andar(r); else arquivos.push(r);
  }
})('marce');

// ZIP simples (deflate), data fixa para o pacote não mudar à toa
const DATA = (((2026 - 1980) << 9) | (1 << 5) | 1), HORA = 0;
const locais = [], centrais = [];
let pos = 0;
for (const nome of arquivos) {
  const dados = fs.readFileSync(path.join(src, nome));
  const comp = zlib.deflateRawSync(dados, { level: 9 });
  const crc = zlib.crc32(dados) >>> 0;
  const n = Buffer.from(nome, 'utf8');
  const loc = Buffer.alloc(30);
  loc.writeUInt32LE(0x04034b50, 0); loc.writeUInt16LE(20, 4); loc.writeUInt16LE(0x0800, 6);
  loc.writeUInt16LE(8, 8); loc.writeUInt16LE(HORA, 10); loc.writeUInt16LE(DATA, 12);
  loc.writeUInt32LE(crc, 14); loc.writeUInt32LE(comp.length, 18); loc.writeUInt32LE(dados.length, 22);
  loc.writeUInt16LE(n.length, 26); loc.writeUInt16LE(0, 28);
  const cen = Buffer.alloc(46);
  cen.writeUInt32LE(0x02014b50, 0); cen.writeUInt16LE(20, 4); cen.writeUInt16LE(20, 6);
  cen.writeUInt16LE(0x0800, 8); cen.writeUInt16LE(8, 10); cen.writeUInt16LE(HORA, 12); cen.writeUInt16LE(DATA, 14);
  cen.writeUInt32LE(crc, 16); cen.writeUInt32LE(comp.length, 20); cen.writeUInt32LE(dados.length, 24);
  cen.writeUInt16LE(n.length, 28); cen.writeUInt32LE(pos, 42);
  locais.push(loc, n, comp); centrais.push(cen, n);
  pos += 30 + n.length + comp.length;
}
const central = Buffer.concat(centrais);
const fim = Buffer.alloc(22);
fim.writeUInt32LE(0x06054b50, 0); fim.writeUInt16LE(arquivos.length, 8); fim.writeUInt16LE(arquivos.length, 10);
fim.writeUInt32LE(central.length, 12); fim.writeUInt32LE(pos, 16);
fs.writeFileSync(saida, Buffer.concat([...locais, central, fim]));

// versao.json
const versao = fs.readFileSync(path.join(src, 'marce', 'versao.rb'), 'utf8').match(/VERSAO = '([^']+)'/)[1];
const notas = (versoes.find((v) => v.versao === versao) || { notas: [] }).notas;
const sha = crypto.createHash('sha256').update(fs.readFileSync(saida)).digest('hex');
fs.writeFileSync(path.join(raiz, 'versao.json'),
  JSON.stringify({ versao, rbz: 'dist/marce.rbz', sha256: sha, notas }, null, 2), 'utf8');
console.log(`versão ${versao} · sha256 ${sha.slice(0, 12)} · ${notas.length} novidades · ${arquivos.length} arquivos`);
console.log(`Pacote: ${saida}`);
