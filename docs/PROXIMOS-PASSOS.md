# Próximos passos · revisão de 18/12/2026, 3h50

Revisado por outra conversa do Claude, que tem acesso ao PC da Laís e não mexe no código para não conflitar com você.

## Situação
- ✅ 1.42.0 (ferramentas), 1.43.0 (M01/P01) e 1.44.0 (vistas, cortes e central): `npm test` passando (50 testes, 0 falhas).
- ✅ A 1.44.0 já está instalada no SketchUp 2027 da Laís. O SHA confere com o `versao.json`.
- ⏳ Falta a Laís testar no SketchUp: M01 numa cópia de M00, cenas e cortes.

## Agora: etapa 1b · ferragens por tabela (o plugin põe ferragem errada)
Use o que já existe (`ferragens_fabrica.json` + pasta `ferragens/` com os .skp). Não reescreva tudo.
1. Crie `ferragens_regras.json` editável por ela, com a regra separada do código:
   - corrediça: profundidade útil da gaveta → comprimento comercial (250, 300, 350, 400, 450, 500, 550 mm), sempre o maior que couber, com folga de fundo de 10 mm
   - dobradiça: altura da porta → quantidade (até 90 cm = 2; 90–160 = 3; 160–200 = 4; acima = 5), a 10 cm das pontas e o resto distribuído
   - tipo por móvel: reta, curva ou supercurva conforme a porta sobrepõe, meia sobrepõe ou fica embutida
   - puxador por tipo de móvel (padrão da Laís): cava 45° nas bases (pia, ilha, gourmet), tech nas torres e lavabo, passante nos aéreos, fecho toque no rack, porta oculta sem puxador
2. Encaixe: sempre pelo componente pronto com ponto de origem no furo/caneco, nada de posição calculada do zero.
3. Uma função por vez, nesta ordem: dobradiças → corrediças → puxadores. Cada uma com teste em 3 móveis padrão (gaveteiro, armário de porta, aéreo) em `test/` e no Autoteste.
4. Conferência técnica avisando: corrediça que não cabe, porta alta com poucas dobradiças, puxador em conflito com porta vizinha.
5. Lance como 1.45.0, com notas simples em português no `versao.json`.

## Depois, na ordem do BRIEFING-CLAUDE-CODE.md
- 2: fábrica de conteúdo completa (a v1 é um app no Claude: "Fábrica de conteúdo · laís 3d")
- 1c: detalhamento no LayOut
- 1d: decoração por IA
- 1e: render por IA, tudo integrado

## Regras
- Uma versão por vez, sempre com `npm test` passando antes de lançar.
- Nunca testar em arquivo de cliente. O SketchUp dela dá BugSplat: tudo dentro de `start_operation`/`abort_operation`.
- Se precisar de uma informação dela (marca de ferragem etc.), pergunte uma coisa só e siga com o padrão acima enquanto isso.
