#!/bin/bash
# Copia a janela da planê.mob para o site (controle/public/mob/editor): edita móveis e caderno
# no navegador, sem o SketchUp. As texturas do catálogo vêm direto do repositório do plugin.
# Uso: tools/publicar_site.sh ../controle
set -e
SITE="${1:-../controle}"
DEST="$SITE/public/mob/editor"
RAMO="claude/elegant-archimedes-k2hbjw"
rm -rf "$DEST"; mkdir -p "$DEST"
cp -r src/marce/ui/* "$DEST/"
rm -f "$DEST/autoteste.html"
BASE="https://raw.githubusercontent.com/arqlais/plugins/$RAMO/src/marce/texturas/catalogo/"
python3 - "$DEST/index.html" "$BASE" <<'PY'
import sys
p, base = sys.argv[1], sys.argv[2]
h = open(p, encoding='utf-8').read()
h = h.replace('<script src="engine.js"></script>', '<script>window.MARCE_TEX_BASE=' + repr(base) + ';window.MARCE_SITE=true;</script>\n<script src="engine.js"></script>', 1)
open(p, 'w', encoding='utf-8').write(h)
PY
echo "editor copiado para $DEST"
