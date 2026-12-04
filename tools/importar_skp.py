#!/usr/bin/env python3
# Importa .skp de fabricantes (pasta ou .zip) para a biblioteca de fábrica da planê.mob.
#
#   python3 -I tools/importar_skp.py "pasta ou arquivo.zip" [--marca Deca] [--categoria cuba] [--testar]
#
# Para cada .skp: adivinha categoria (cuba, torneira, cooktop, eletro, puxador, corrediça,
# dobradiça, aramado...), marca e código pelo nome do arquivo e da pasta, copia para ferragens/,
# confere o SHA-256 e acrescenta em src/marce/ferragens_fabrica.json (sobe a versão da lista,
# e o plugin baixa os novos sozinho na próxima vez que a biblioteca abrir).
# --testar só mostra o que faria. Miniaturas vão para a pasta de rascunho indicada em --miniaturas.
import hashlib, json, os, re, shutil, sys, tempfile, unicodedata, zipfile

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANIFESTO = os.path.join(RAIZ, 'src', 'marce', 'ferragens_fabrica.json')
PASTA = os.path.join(RAIZ, 'ferragens')
MARCAS = ['Deca', 'Tramontina', 'Franke', 'Docol', 'Fabrimar', 'Lorenzetti', 'Celite', 'Roca', 'Incepa', 'Mekal', 'Elleve',
          'Blum', 'Hafele', 'Häfele', 'FGV', 'Hettich', 'Grass', 'Masutti', 'Rometal', 'Zen', 'Brax', 'Archi', 'ItalyLine', 'Oruy',
          'Electrolux', 'Brastemp', 'Consul', 'Fischer', 'Suggar', 'Midea', 'Samsung', 'LG', 'Bosch', 'Philco']
CATS = [('cuba', r'\bcuba|\bpia\b|lavat[óo]rio|tanque'), ('torneira', r'torneira|misturador|monocomando|\bbica\b|ducha'),
        ('cooktop', r'cooktop|cook top|fog[ãa]o|indu[çc][ãa]o'),
        ('eletro', r'forno|micro.?ondas|lava.?lou[çc]as|geladeira|refrigerador|coifa|depurador|adega'),
        ('corredica', r'corredi|trilho|tandem|telesc'), ('dobradica', r'dobradi|caneco|articulador'), ('correr', r'correr|deslizante'),
        ('aramado', r'tempero|lixeira|cesto|aramad|fruteira|organizador|calceiro|sapateira'),
        ('puxador', r'puxador|pux\b|al[çc]a|perfil|bot[ãa]o')]


def slug(s):
    return re.sub(r'[^a-z0-9]+', '-', unicodedata.normalize('NFD', s.lower()).encode('ascii', 'ignore').decode()).strip('-')[:70]


def fixu(s):
    return re.sub(r'#U([0-9a-fA-F]{4})', lambda m: chr(int(m.group(1), 16)), s).replace('+', ' ')


def ler_args():
    a = sys.argv[1:]
    if not a:
        print(__doc__ or 'uso: importar_skp.py pasta|arquivo.zip [--marca X] [--categoria Y] [--testar]')
        sys.exit(1)
    op = {'origem': a[0], 'marca': None, 'categoria': None, 'testar': '--testar' in a, 'miniaturas': None}
    for k in ('marca', 'categoria', 'miniaturas'):
        if '--' + k in a:
            op[k] = a[a.index('--' + k) + 1]
    return op


def miniatura(caminho):
    # o .skp é um zip por dentro: a miniatura do modelo fica em meta/model_thumbnail.png
    try:
        with zipfile.ZipFile(caminho) as z:
            return z.read('meta/model_thumbnail.png')
    except Exception:
        dados = open(caminho, 'rb').read()
        i = dados.find(b'meta/model_thumbnail.png')
        return None if i < 0 else b''


def main():
    op = ler_args()
    tmp = None
    origem = op['origem']
    if origem.lower().endswith('.zip'):
        tmp = tempfile.mkdtemp()
        with zipfile.ZipFile(origem) as z:
            for n in z.namelist():
                if n.lower().endswith('.skp') and '..' not in n:
                    z.extract(n, tmp)
        origem = tmp
    man = json.load(open(MANIFESTO, encoding='utf-8'))
    ja = {i['arquivo'] for i in man['itens']}
    shas = {i.get('sha256') for i in man['itens']}
    novos, pulados = [], []
    for raiz, _, fs in os.walk(origem):
        for f in sorted(fs):
            if not f.lower().endswith('.skp'):
                continue
            src = os.path.join(raiz, f)
            pastas = [fixu(p) for p in os.path.relpath(raiz, origem).split(os.sep) if p != '.']
            nome = re.sub(r'\s+', ' ', fixu(f[:-4]).replace('_', ' ')).strip()
            texto = ' '.join(pastas + [nome])
            cat = op['categoria'] or next((c for c, rx in CATS if re.search(rx, texto, re.I)), 'outro')
            marca = op['marca'] or next((m for m in MARCAS if re.search(r'\b' + re.escape(m) + r'\b', texto, re.I)), '')
            codigo = (re.search(r'\b((?:[A-Z]{1,3}[.\-]?)?\d{4,6}(?:[.\-][A-Z0-9]{1,6})*)\b', nome) or [None, ''])[1] if re.search(r'\d{3}', nome) else ''
            sha = hashlib.sha256(open(src, 'rb').read()).hexdigest()
            arq = slug((marca + '-' if marca and marca.lower() not in nome.lower() else '') + nome) + '.skp'
            if arq in ja or sha in shas:
                pulados.append(nome)
                continue
            tam = os.path.getsize(src)
            if tam > 95 * 1024 * 1024:
                pulados.append(nome + ' (maior que 95 MB: o GitHub não serve)')
                continue
            item = {'arquivo': arq, 'nome': nome, 'marca': marca, 'categoria': cat, 'encaixe': 'esticar' if cat in ('corredica',) else 'real',
                    'sha256': sha, 'bytes': tam}
            if codigo:
                item['codigo'] = codigo
            if cat == 'corredica':
                item['tipo'] = 'oculta' if re.search(r'oculta|invis', texto, re.I) else 'telescopica'
            novos.append((src, item))
            ja.add(arq); shas.add(sha)
            if op['miniaturas']:
                png = miniatura(src)
                if png:
                    os.makedirs(op['miniaturas'], exist_ok=True)
                    open(os.path.join(op['miniaturas'], arq[:-4] + '.png'), 'wb').write(png)
    por_cat = {}
    for _, it in novos:
        por_cat.setdefault(it['categoria'], []).append(it)
    for c, its in sorted(por_cat.items()):
        print('%s (%d)' % (c, len(its)))
        for it in its[:400]:
            print('   %-60s %s %s %6.1f MB' % (it['nome'][:60], it['marca'] or '-', it.get('codigo', ''), it['bytes'] / 1048576))
    print('novos: %d · já estavam: %d · total %.1f MB' % (len(novos), len(pulados), sum(i['bytes'] for _, i in novos) / 1048576))
    if op['testar'] or not novos:
        return
    os.makedirs(PASTA, exist_ok=True)
    for src, it in novos:
        shutil.copyfile(src, os.path.join(PASTA, it['arquivo']))
        man['itens'].append(it)
    man['versao'] = int(man.get('versao', 1)) + 1
    json.dump(man, open(MANIFESTO, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    print('lista de fábrica na versão', man['versao'])
    if tmp:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == '__main__':
    main()
