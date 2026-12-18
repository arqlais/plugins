#!/usr/bin/env bash
# Gera dist/marce.rbz e versao.json (o trabalho fica em tools/empacotar.js, só precisa do Node)
set -euo pipefail
cd "$(dirname "$0")/.."
node tools/empacotar.js
