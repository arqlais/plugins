# Próximos passos · revisão de 18/12/2026, 3h50

Revisado por outra conversa do Claude, que tem acesso ao PC da Laís e não mexe no código para não conflitar com você.

## Situação
- ✅ 1.42.0 (ferramentas), 1.43.0 (M01/P01) e 1.44.0 (vistas, cortes e central): `npm test` passando (50 testes, 0 falhas).
- ✅ A 1.44.0 já está instalada no SketchUp 2027 da Laís. O SHA confere com o `versao.json`.
- ⏳ Falta a Laís testar no SketchUp: M01 numa cópia de M00, cenas e cortes.
- 🆕 1.44.3 (18/12): junta a 1.44.2 (cenas no Windows, M01 com o móvel inteiro) com a 1.44.1 (corte frontal desvia da chapa do fundo duplo) e um autoteste novo das vistas e cortes. Para conferir no PC dela: SketchUp com **Arquivo › Novo** (arquivo vazio, nunca de cliente) → Extensões › planê.mob › Modelo e plugin › Autoteste. O cartão "detalhamento (vistas e cortes)" monta um armário de teste, cria as cenas, lê a imagem de cada corte e diz se mostra o lado de dentro; desfaz tudo no fim. Copiar o resultado e trazer para a conversa.


## ✅ RESOLVIDO na 1.44.2 (testado no SketchUp 2027 da Laís às 8h39) · teste real no SketchUp 2027 da Laís (18/12, 3h55, versão 1.44.0)
Teste feito num M00 de teste (`Downloads\plane-mob\testes\Teste M01`), não em arquivo de cliente.
- ✅ "Gerar arquivo do móvel" criou `M01 - Balcão cozinha.skp` e `M02 - Aéreo cozinha.skp`, renomeou os móveis no M00 e não quebrou nada.
- ✅ `criar_cenas` manual: 7 cenas + Corte A e Corte B certos (vista frontal, laterais, superior, cortes, isométrica).
- ❌ **BUG 1, cenas automáticas não rodam ao abrir o M01.** `Detalhar.pendentes` lê com `Sketchup.read_default`, e no Windows o SketchUp tenta **executar** o texto salvo. Com caminhos como `C:/users/lalaa/...` isso dá `SyntaxError` ("unknown regexp options - lalaa"). É `ScriptError`, não `StandardError`, então o `rescue` não pega e o `ao_abrir` morre.
  - Correção já aplicada **só no PC dela**, em `Plugins\marce\detalhar.rb`: a lista fica em `%APPDATA%\planemob\pendentes.json` (métodos `arquivo_pendentes`, `pendentes`, `salvar_pendentes`) e `ao_abrir` e `pendentes` usam `rescue StandardError, ScriptError`.
  - **Leve isso para o repositório** (1.44.2) e procure outros `read_default` que guardam texto com aspas ou caminhos.
- ⚠️ **BUG 2, o M01 perde o móvel da planê.mob.** `inst.definition.save_as` salva só o conteúdo do grupo: no M01 o móvel vira geometria solta, sem o grupo e sem os atributos `marce`/`spec`. Por isso não dá para editar o móvel pelo planê.mob dentro do M01, nem gerar de novo a partir dele.
  - Correção sugerida: dentro de uma operação que é desfeita no fim (`abort_operation`), copie a instância com os atributos, envolva a cópia num grupo novo (`add_group`), zere a transformação da cópia interna e salve a **definição do envoltório**.
  - Teste: abrir o M01 e o planê.mob reconhecer o móvel (Editar móvel funciona).
- Depois de corrigir os dois: lançar a 1.44.2, e aí seguir para as ferragens (abaixo).

## ✅ FEITO nas 1.45.0 (dobradiças), 1.46.0 (corrediças) e 1.47.0 (puxadores), falta a Laís testar · etapa 1b · ferragens por tabela (o plugin põe ferragem errada)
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

## AGORA (próxima tarefa), na ordem do BRIEFING-CLAUDE-CODE.md
- 2: fábrica de conteúdo completa (a v1 é um app no Claude: "Fábrica de conteúdo · laís 3d")
- 1c: detalhamento no LayOut
- 1d: decoração por IA
- 1e: render por IA, tudo integrado

## Regras
- Uma versão por vez, sempre com `npm test` passando antes de lançar.
- Nunca testar em arquivo de cliente. O SketchUp dela dá BugSplat: tudo dentro de `start_operation`/`abort_operation`.
- Se precisar de uma informação dela (marca de ferragem etc.), pergunte uma coisa só e siga com o padrão acima enquanto isso.

## Madrugada de 18/12, rodada 08:41
Feito (uma entrega por vez, `npm test` e `npm run test:ui` passando antes de cada lançamento; outra sessão estava no autoteste das vistas e cortes, então não mexi nesse assunto):
- **1.45.0 · dobradiças por tabela.** Arquivo novo `src/marce/ferragens_regras.json` (regras separadas do código). Quantidade pela altura da porta (até 90 cm = 2; até 160 = 3; até 200 = 4; acima = 5), mais uma se a porta for pesada (4 kg por dobradiça) ou larga (> 60 cm), máximo 6. Centro da 1ª e da última a 10 cm das pontas (14 cm em cima quando há travessa da cava), as do meio distribuídas. Tipo pela montagem: sobreposta = reta, meia sobreposta (divisória) = curva, embutida = super curva. Basculante: até 90 cm de largura = 2, acima = 3.
- **1.46.0 · corrediças por tabela.** Maior comprimento comercial que cabe (250 a 550 mm) com 10 mm de folga no fundo, em todas as gavetas (normais, internas, bandejas, sapateira, calceiro, torre). Antes ia até 600: agora segue a regra (máx. 550).
- **1.47.0 · puxadores por tipo de móvel.** Cava nos balcões e gaveteiros, passante nos aéreos, perfil nas torres, torre de geladeira e gabinete (lavabo), toque no rack; os outros tipos continuam cava. Só para móvel novo: móvel salvo mantém o puxador. Trocar o tipo leva o padrão junto, a não ser que ela tenha escolhido outro. O padrão salvo dela ("salvar como padrão") continua mandando nas medidas; o tipo vem da regra, exceto se o padrão salvo for o puxador da biblioteca.
- **Como ela edita:** Extensões › planê.mob › Marcenaria › Regras das ferragens (ou pela Central, "regras das ferragens"). Cria uma cópia em `%APPDATA%\marce\ferragens_regras.json` e abre. Número errado volta para o padrão daquele item; erro de digitação no arquivo mostra um aviso e usa a de fábrica. Apagar a cópia volta tudo ao padrão.
- **Conferência técnica:** porta com menos dobradiças do que a regra pede (porta baixa ou máximo baixo nas regras), gaveta rasa demais para a menor corrediça, puxadores de frentes vizinhas a menos de 2 cm.
- **Testes:** `conferirDobradicas`, `conferirCorredicas` e `conferirPuxadores` no motor, usados nos testes (3 móveis padrão + todos os cenários + regras editadas) e no Autoteste do SketchUp (cada móvel ganhou 3 linhas novas). 57 testes do motor e 51 do Ruby (43 + 8 da atualização) passando.
- Encaixe pelo componente: as dobradiças da biblioteca já entram pelo caneco (`colocar_dobradica`); não mudou.

Versão lançada: **1.47.0** (SHA no `versao.json` confere com `dist/marce.rbz`).

Para a Laís testar (no SketchUp, botão "Atualizar planê.mob" na barra, num arquivo novo, nunca de cliente):
1. Autoteste (Extensões › planê.mob › Modelo e plugin › Autoteste): as linhas "dobradiças pela tabela", "corrediças pela tabela" e "puxadores sem encostar" devem sair ok, e "regras das ferragens (tabela)" no ambiente.
2. Um guarda-roupa de 2,5 m: portas com 5 dobradiças, a de baixo e a de cima a 10 cm das pontas.
3. Um gaveteiro de 50 cm de fundo: corrediça de 450 mm na lista de compras.
4. Um aéreo novo: já vem com porta passante; um rack novo: toque.
5. Abrir "Regras das ferragens", trocar a distância das pontas para 80, salvar, abrir o móvel de novo e gerar: dobradiças a 8 cm.

Dúvidas para a Laís (segui o padrão enquanto isso):
- "Puxador tech" nas torres e lavabo: usei o **perfil de alumínio** da planê.mob. Se o tech for outro modelo (marca/linha), dá para cadastrar na biblioteca e ligar.
- "Porta oculta sem puxador": a planê.mob ainda não tem um tipo "porta oculta"; hoje é só escolher "sem puxador" ou "toque" nessa porta.
- Corrediças: confirmar se ela compra 550 como maior (antes o plugin usava até 600) e de qual marca.

Pendente (próximo da lista): 2 · fábrica de conteúdo completa (precisa decidir onde construir: app no Claude ou web app; ver BRIEFING). Depois 1c detalhamento no LayOut, 1d decoração por IA, 1e render por IA.

## Madrugada de 18/12, rodada 08:58
Os bugs do M01 (1.44.2) e as ferragens (1.45.0 a 1.47.0) já estavam feitos por outra sessão minutos antes, então não mexi nesses assuntos. O item 2 (fábrica de conteúdo) não fica neste repositório e depende de a Laís escolher onde construir (app no Claude ou web app) e do código da v1 que está só no PC dela; pulei para o próximo do plugin, **1c detalhamento**, primeira parte.

Feito (`npm test` e `npm run test:ui` passando: 57 do motor, 43 + 8 do Ruby, 39 do detalhamento simulado):
- **1.48.0 · cotas no próprio móvel do M01** (arquivo novo `src/marce/cotas.rb`, só matemática, e a parte do SketchUp em `detalhar.rb`). As cotas ficam no modelo, não na janela do LayOut:
  - vista frontal (de cada braço, no L): largura total e de cada módulo embaixo; corrente de alturas à direita (piso → móvel suspenso, cada bloco, vão bancada → aéreo) e altura total por fora quando há mais de um bloco
  - cada gaveta cotada (altura de cada frente; gaveta interna fica de fora), do lado do móvel mais perto do gaveteiro, numa fileira própria
  - ripas: largura de cada uma alternando em cima e embaixo, mais o vão entre as duas primeiras
  - vistas laterais (esquerda e direita): profundidade embaixo, profundidade do aéreo em cima, alturas do lado da parede
  - nada sobreposto: cada fileira tem a sua distância do móvel (passo = 5% do móvel, entre 6 e 20 cm); `CotasPlano.sobrepostas` confere nos testes
  - cada vista numa etiqueta ("planê.mob · cotas vista frontal", "… lateral esquerda"…) e cada cena mostra só as dela; isométrica, superior e cortes ficam sem cotas
  - as cotas saem junto com as cenas (automático ao abrir o M01 ou "Criar cenas"); menu novo Detalhamento › **Refazer as cotas do móvel** (e na Central, "cotas do móvel") para depois de mexer no móvel, que também vale para cenas feitas em versões antigas
- O corte frontal agora passa no balcão **e** no aéreo quando os dois estão no mesmo arquivo (fica no meio da profundidade que os dois têm em comum).
- Autoteste do detalhamento ganhou 2 linhas: "cotas no móvel" e "cada cena mostra só as cotas dela".

Versão lançada: **1.48.0** (SHA no `versao.json` confere com `dist/marce.rbz`).

Para a Laís testar (botão "Atualizar planê.mob" na barra, reiniciar o SketchUp, num arquivo de teste, nunca de cliente):
1. Autoteste num arquivo novo: as linhas novas "cotas no móvel" e "cada cena mostra só as cotas dela" devem sair ok.
2. Num M00 de teste, gerar um M01 de um balcão com gaveteiro: ao abrir, a vista frontal deve mostrar largura, módulos, altura e cada gaveta; a lateral, a profundidade.
3. Mandar o M01 para o LayOut e conferir se o tamanho do texto das cotas ficou bom na escala da prancha (se ficar grande ou pequeno, dá para ajustar o estilo das cotas no SketchUp em Janela › Informações do modelo › Cotas).

Dúvidas para a Laís (segui o padrão enquanto isso):
- Largura dos módulos: medi de eixo a eixo das laterais (a medida do módulo). Se ela preferir o vão livre interno, é uma troca pequena.
- Cotas internas nos cortes (prateleiras, vãos internos) ainda não: os cortes ficam sem cotas por enquanto.

Pendente (próximo da lista):
- 1c, segunda parte: cotas internas nos cortes (prateleiras, vãos, gavetas por dentro), cota da iluminação sem sobrepor, e a montagem das pranchas no LayOut (a API do LayOut no Ruby permite criar o .layout com as cenas; fazer numa rodada própria).
- 2 · fábrica de conteúdo: precisa da decisão dela (app no Claude ou web app) e do `fabrica-v1-index.html`, que está só no PC dela.
- 1d decoração por IA, 1e render por IA.

## Madrugada de 18/12, rodada 09:07 (pedida pela Laís às 9h)
Decisão anotada: o próximo da lista seria o 2 (fábrica de conteúdo completa), mas ela não cabe no plugin (é outro app, depende da escolha app no Claude × web app e do `fabrica-v1-index.html`, que está só no PC dela). Segui no **1c (detalhamento no LayOut)**, que já tinha começado na 1.48.0. Só havia commits meus da rodada anterior, nenhum de outra sessão.

Feito (uma entrega por vez; `npm test` e `npm run test:ui` passando antes de cada lançamento; detalhamento simulado com 44 testes):
- **1.49.0 · cotas internas nos cortes.** Corte lateral: vão livre entre cada prateleira (na frente, por fora), profundidade no corte e a das prateleiras mais rasas. Corte frontal: vão livre de cada módulo, largura total, altura e o vão entre as prateleiras dentro de cada módulo. As cotas ficam no plano do corte, do lado da câmera, cada corte na sua etiqueta ("planê.mob · cotas corte A"…) e cada cena mostra só as dela. Fundo de gaveta, corrediça, dobradiça, puxador e LED não contam como prateleira. Autoteste: linha nova "cotas internas nos cortes (vão livre)".
- **1.50.0 · pranchas no LayOut.** Menu Detalhamento › **Montar as pranchas no LayOut** (e na Central, "pranchas no LayOut"). Arquivo novo `src/marce/pranchas_layout.rb`: a diagramação (só matemática, testada) põe as vistas numa folha A3 deitada, os cortes na seguinte e a isométrica no fim, na maior escala em que cabem juntas (1:10, 1:20, 1:25… até 1:50; se não couber, divide em folhas, todas na mesma escala), com o nome e a escala embaixo de cada vista e nada sobreposto. A montagem usa a API do LayOut que vem no SketchUp (`Layout::Document`, `Layout::SketchUpModel` com a cena e a escala), salva `M01 - Nome.layout` na pasta do móvel e pergunta se abre no LayOut. Nunca escreve por cima de um .layout que já existe (sai "(2)"). O título leva só o nome do arquivo do móvel; nada de carimbo nem dado de cliente. Pede o arquivo salvo, porque o LayOut lê as cenas do .skp. Autoteste: linha "LayOut disponível para montar as pranchas".

Versões lançadas: **1.49.0** e **1.50.0** (SHA no `versao.json` confere com `dist/marce.rbz`).

⚠️ A montagem no LayOut foi testada com um LayOut simulado (não há LayOut aqui). A chamada à API segue a documentação do SketchUp, mas é a primeira vez que roda de verdade: testar num M01 de teste.

Para a Laís testar (botão "Atualizar planê.mob" na barra, reiniciar o SketchUp, nunca em arquivo de cliente):
1. Autoteste num arquivo novo: "cotas internas nos cortes (vão livre)" e "LayOut disponível para montar as pranchas" devem sair ok.
2. Abrir um M01 de teste (com prateleiras), criar as cenas e olhar um corte lateral e o frontal: vãos entre prateleiras e vãos dos módulos cotados.
3. Salvar e usar Extensões › planê.mob › Detalhamento › Montar as pranchas no LayOut. Abrir o .layout: conferir se cada janela mostra a cena certa, se a escala bate e se as cotas ficaram legíveis. Se o LayOut pedir para renderizar, é normal na primeira vez.

Dúvidas para a Laís (segui o padrão enquanto isso):
- Folha A3 deitada e textos simples. Se ela tiver um modelo de prancha (.layout com o carimbo dela, sem dados de cliente), dá para montar em cima dele.
- A isométrica vai sozinha numa folha, sem escala. Prefere junto das vistas?

Pendente (próximo da lista):
- 1c, acabamento: usar o modelo de prancha dela no LayOut; cotas da iluminação (LED) sem sobrepor; cotas das gavetas por dentro.
- 2 · fábrica de conteúdo: aguardando a decisão dela e o `fabrica-v1-index.html`.
- 1d decoração por IA e 1e render por IA (precisam do modelo de cobrança BYOK e de chave de API; fazer numa rodada própria, com o plano curto antes).

## Madrugada de 18/12, rodada 09:20
Outra sessão tinha lançado a 1.49.0 e a 1.50.0 (detalhamento no LayOut, 1c) cinco minutos antes, então não mexi no 1c. O 2 (fábrica de conteúdo) continua parado esperando a decisão dela e o `fabrica-v1-index.html`. Peguei o próximo da lista, **1d decoração**, pela parte que não depende de IA nem de chave de API: o **nome personalizado** (letras de feltro editáveis em texto e cor, que está no briefing).

Feito (`npm test` e `npm run test:ui` passando: 57 do motor, 43 + 8 do Ruby, 20 das ferramentas no SketchUp simulado, 5 delas novas):
- **1.51.0 · nome em letras de feltro.** Arquivo novo `src/marce/kit/nome.rb`, dentro da janela das ferramentas (botão novo "nome"). Menu novo Extensões › planê.mob › **Decoração** › Nome em letras de feltro; na Central, grupo novo "decoração"; no botão direito, "Editar nome de feltro" quando um nome está selecionado.
  - texto até 30 letras; letra reta (Segoe UI), infantil (Comic Sans), cursiva (Segoe Script), clássica (Georgia) ou outra fonte digitada; altura (3 a 150 cm), espessura do feltro e espaço entre as letras
  - cada letra é um grupo com a cor dela (uma cor, duas alternadas ou colorido), nas 8 cores de feltro: rosé, mostarda, sálvia, terracota, azul-petróleo, rosé claro, cinza e cru; ou a palavra inteira numa peça só (para a cursiva)
  - clicar na parede (até dentro de um grupo): o meio do nome fica no ponto clicado, de frente para fora, 1 mm afastado da parede (não pisca); com uma face selecionada vai no meio dela; sem nada, em pé na origem
  - nada sobreposto: cada letra começa depois da anterior, medindo a letra de verdade
  - editável: selecionar o nome traz as opções de volta para a janela e "atualizar" troca no mesmo lugar; tudo numa operação só (um Ctrl+Z)
  - etiqueta "planê.mob · decoração"; o resultado mostra largura, altura e quantas peças de cada cor de feltro
- Autoteste (ambiente): linha nova "nome em letras de feltro (fonte 3D)", monta "Ana" e desfaz.

Versão lançada: **1.51.0** (SHA no `versao.json` confere com `dist/marce.rbz`).

Para a Laís testar (botão "Atualizar planê.mob" na barra, reiniciar o SketchUp, num arquivo novo, nunca de cliente):
1. Autoteste: a linha "nome em letras de feltro (fonte 3D)" deve sair ok.
2. Desenhar uma parede, abrir Extensões › planê.mob › Decoração › Nome em letras de feltro, escrever um nome, "clicar na parede": o nome sai em pé, centralizado no clique, letra por letra.
3. Selecionar o nome, trocar a fonte para cursiva e "palavra inteira", atualizar: troca no mesmo lugar.
4. Conferir se as fontes ficaram bonitas no SketchUp dela (a prévia da janela é aproximada).

Dúvidas para a Laís (segui o padrão enquanto isso):
- Fontes: usei as que vêm em todo Windows. Se ela tiver a fonte que usa nos letreiros de feltro, é só escolher "outra fonte" e digitar o nome; se gostar, vira opção fixa.
- Cores do feltro: usei a paleta laís 3d + mostarda, sálvia, cinza e cru. Trocar ou acrescentar é uma linha no `nome.rb`.

Pendente (próximo da lista):
- 1d, resto: painel com as abas criar · decorar · acervo · histórico, biblioteca por categoria, variações A/B/C, estilos; a parte de IA (imagem → objeto 3D) precisa do modelo BYOK e de chave de API: fazer com o plano curto antes.
- 1c, acabamento: modelo de prancha dela no LayOut, cotas da iluminação e das gavetas por dentro.
- 2 · fábrica de conteúdo: aguardando a decisão dela e o `fabrica-v1-index.html`.
- 1e render por IA.

## 18/12, rodada 09:35 (a Laís pediu para seguir: "sim bora")
Ninguém tinha mexido no repositório desde a 1.51.0. Segui no **1d decoração**, sem IA: o **acervo**.

Feito (`npm test` e `npm run test:ui` passando; ferramentas simuladas com 23 testes, 3 novos do acervo):
- **1.52.0 · acervo de decoração.** Arquivo novo `src/marce/kit/acervo.rb`, botão "acervo" na janela das ferramentas (agora em 2 linhas de 4), menu Decoração › Acervo de decoração e na Central.
  - guardar: seleção de grupos/componentes → `%APPDATA%\marce\acervo\<id>.skp` + miniatura `<id>.png` + ficha em `fichas.json` (nome, categoria, estilo, medidas L × P × A, data, usos). Vários objetos juntos viram uma composição. O nome vem do campo, ou do nome do grupo/componente
  - o salvamento é feito com cópias num envoltório, com o meio da base na origem, dentro de uma operação desfeita no fim: o arquivo aberto não muda (testado)
  - categorias do briefing: parede, quadros, objetos, piso, tapetes, luminárias, têxteis, mesas e pufes; estilo minimalista ou maximalista (filtro dos dois)
  - colocar: carrega o .skp uma vez (componente "Nome (acervo)", reaproveitado nas próximas) e usa o posicionar do SketchUp: a base fica no ponto clicado
  - "usados por último" = histórico (os 12 últimos colocados); tirar do acervo apaga só os arquivos do acervo
- Autoteste (ambiente): linha "acervo de decoração" (pasta e quantos objetos).

Versão lançada: **1.52.0** (SHA no `versao.json` confere com `dist/marce.rbz`).

Para a Laís testar (botão "Atualizar planê.mob", reiniciar, arquivo de teste):
1. Selecionar um vaso ou quadro (grupo/componente), abrir Decoração › Acervo de decoração, escolher categoria e guardar: aparece no "meu acervo" com miniatura.
2. Abrir outro arquivo, clicar em "colocar" e clicar no piso: o objeto vem em pé no ponto.
3. Guardar o nome de feltro (selecionado) em "parede".

Pendente (próximo da lista):
- 1d: variações A/B/C do ambiente (guardar e alternar conjuntos de decoração por cena), blocos dinâmicos; a parte com IA (imagem/Pinterest → objeto 3D) precisa do BYOK e da chave: plano curto antes.
- 1c acabamento, 2 fábrica de conteúdo (aguardando decisão), 1e render por IA.
