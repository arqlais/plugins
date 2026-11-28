# Texturas do catálogo: reduz as imagens dos fabricantes (máx. 1024 px, JPG 82) e gera a lista.
# Uso: python3 -I tools/processar_texturas.py "pasta/1. texturas"
import os,re,sys,json,unicodedata,io,base64
from PIL import Image
Image.MAX_IMAGE_PIXELS=None
SRC=sys.argv[1]; OUT='/home/user/plugins/src/marce/texturas/catalogo'; THUMB='/home/user/plugins/src/marce/ui/texturas_catalogo'
os.makedirs(OUT,exist_ok=True); os.makedirs(THUMB,exist_ok=True)
def fixu(s): return re.sub(r'#U([0-9a-fA-F]{4})',lambda m:chr(int(m.group(1),16)),s)
def slug(s): return re.sub(r'[^a-z0-9]+','-',unicodedata.normalize('NFD',s.lower()).encode('ascii','ignore').decode()).strip('-')
MADEIRA=re.compile(r'carvalho|freij|nogue|noce|nogal|imbuia|cedro|teca|teka|louro|jequitib|cumaru|ipe|ip[êe]|pinus|pinho|fresno|olmo|amendo|carmel|acacia|ac[áa]cia|ébano|ebano|tauari|cipres|cipr|wood|madeira|itapu|canela|castanh|cerejeira|jatob|mogno|curupixa|freixo|nogal|tatto|rovere|elmo|baru|barrique|catedral|sonora|caribe|antiqua|ameixa|amendoeira|cumaru|marfim',re.I)
itens=[]; seen=set()
for raiz,_,fs in os.walk(SRC):
  for f in sorted(fs):
    ext=f.rsplit('.',1)[-1].lower()
    if ext not in ('jpg','jpeg','png','tif','tiff'): continue
    rel=os.path.relpath(os.path.join(raiz,f),SRC); partes=[fixu(p) for p in rel.split(os.sep)]
    marca=partes[0].title() if partes[0].isupper() else partes[0]
    linha=partes[1] if len(partes)>2 else ''
    base=fixu(f.rsplit('.',1)[0])
    if re.match(r'(?i)c[óo]pia de ',base): base=re.sub(r'(?i)^c[óo]pia de ','',base)
    # medida real
    larg=None
    m=re.search(r'(\d+[.,]?\d*)\s*[xX]\s*(\d+[.,]?\d*)\s*(mm|cm|m)?',base)
    if m:
      a=float(m.group(1).replace(',','.')); b=float(m.group(2).replace(',','.')); un=(m.group(3) or '').lower()
      f2=1000 if (un=='m' or a<10) else (1 if un=='mm' or a>400 else 10)
      larg=round(min(a,b)*f2)
    nome=base
    nome=re.sub(r'(?i)^(berneck|arauco|duratex|guararapes)\s*-\s*','',nome)
    nome=re.sub(r'\d+[.,]?\d*\s*(mm|cm|m)?\s*[xX]\s*\d+[.,]?\d*\s*(mm|cm|m)?','',nome)
    nome=re.sub(r'_\d{4,}.*$','',nome)
    if marca.lower()=='guararapes':
      mm=re.match(r'(.*?)_linha_(.*?)(_gu?a?r?a?rapes.*)?$',nome,re.I)
      if mm: nome=mm.group(1); linha='Linha '+re.sub(r'_?gu?a?r?a?rapes.*$','',mm.group(2)).replace('_',' ').title()
      nome=nome.replace('_',' ')
    elif marca.lower()=='duratex':
      nome=re.sub(r'_(Design|Essencial|Velluto|Trama|Cristallo|Sense|Original|Acetinatta|Thera|Conceito|Prisma|Singular|Duna|Cross|Essencial Wood|Wood)$','',nome,flags=re.I)
      nome=re.sub(r'^(Design|Essencial)_','',nome,flags=re.I)
      nome=re.sub(r'(?<=[a-zà-ú])(?=[A-ZÀ-Ú])',' ',nome)
    nome=nome.replace('_',' ').replace('-',' ')
    nome=re.sub(r'(?i)^(essencial wood|essencial|design|cristallo|velluto|trama|sense|original|acetinatta|thera|conceito|prisma|singular|duna|cross)\s+','',nome)
    nome=re.sub(r'(?i)\s+(\d|menor|maior|final|novo|nova)$','',nome.strip())
    nome=re.sub(r'\s+',' ',nome).strip(' -')
    nome=' '.join(w if w.isupper() and len(w)<=3 else w.capitalize() for w in nome.split())
    if not nome: continue
    ident=slug(marca+'-'+nome)
    if ident in seen: continue
    seen.add(ident)
    try:
      im=Image.open(os.path.join(raiz,f)); im.load()
    except Exception as e:
      print('ERRO',rel,e); continue
    if im.mode not in ('RGB',): im=im.convert('RGB')
    w,h=im.size
    s=min(1.0,1024/max(w,h)); im2=im.resize((max(1,round(w*s)),max(1,round(h*s))),Image.LANCZOS) if s<1 else im
    d=os.path.join(OUT,slug(marca)); os.makedirs(d,exist_ok=True)
    arq=slug(marca)+'/'+slug(nome)+'.jpg'
    im2.save(os.path.join(OUT,arq),'JPEG',quality=82,optimize=True,progressive=True)
    th=im.copy(); th.thumbnail((96,96)); th.save(os.path.join(THUMB,slug(marca)+'-'+slug(nome)+'.jpg'),'JPEG',quality=78)
    px=im.resize((1,1),Image.BOX).getpixel((0,0)); cor='#%02x%02x%02x'%px
    veio=bool(MADEIRA.search(nome+' '+linha))
    itens.append({'id':ident,'marca':marca,'linha':linha,'nome':nome,'cor':cor,'veio':veio,'arquivo':arq,'largura':larg or (1850 if veio else 1200),'bytes':os.path.getsize(os.path.join(OUT,arq))})
json.dump({'versao':1,'pasta':'texturas','itens':itens},open('/home/user/plugins/src/marce/texturas_catalogo.json','w'),ensure_ascii=False,indent=0)
print(len(itens), sum(i['bytes'] for i in itens)//1024//1024,'MB')
# lista para a janela (a janela não lê JSON do disco): texturas_catalogo.js
lst=[{'id':i['id'],'marca':i['marca'],'linha':i['linha'],'nome':i['nome'],'cor':i['cor'],'veio':i['veio'],'tex':i['arquivo'],'texturaLargura':i['largura']} for i in itens]
open('/home/user/plugins/src/marce/ui/texturas_catalogo.js','w').write('/* gerado por tools/processar_texturas.py */\nwindow.MarceTexCat = '+json.dumps(lst,ensure_ascii=False)+';\n')
