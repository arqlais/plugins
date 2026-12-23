# Novidades da planê.mob

## 1.56.4
- Rodapé: não vai mais parar longe da parede. Ele só é puxado para a face de dentro quando é parede mesmo (mesma espessura ao longo do trecho, até 35 cm); cortina, painel, porta ou móvel atrás não puxam mais o rodapé

## 1.56.3
- Ripado: clicando ou selecionando qualquer parte da ilha, as ripas seguem pelas faces que continuam dela sem canto vivo, mesmo quando a curva está em outro grupo ou componente. A curva não fica mais vazia
- Ripado na seleção: vale junto o que estiver selecionado solto e dentro de grupos

## 1.56.2
- A central procura versão nova toda vez que abre (antes só uma vez por dia, e a atualização podia não chegar)
- Ripado na curva: a curva se liga à parte reta também quando as arestas têm alturas diferentes (parte reta até o piso e curva parando no rodapé, por exemplo)

## 1.56.1
- Ripado em ilha com canto arredondado: as faces da curva agora se ligam às retas mesmo com faces viradas ao contrário ou com a curva num grupo próprio dentro da ilha. As ripas dão a volta inteira, sem a curva ficar vazia, e sempre para fora

## 1.56.0
- Ripado: nova opção "do início ao fim" em começar. A primeira ripa encosta no começo da forma e a última no fim; a largura das ripas fica a que você escolheu e só o espaço entre elas se ajusta, o mais perto do que você pediu. A prévia e o resultado mostram o espaço que ficou
- Ripado em volta fechada (cilindro, ilha): a quantidade de ripas é a que deixa o espaço mais perto do pedido

## 1.55.4
- Ripado: clicando numa face da curva (canto arredondado da ilha, cilindro), as ripas fazem a volta inteira: a curva e as partes retas que continuam dela, com o mesmo espaço do começo ao fim. Antes o clique pegava só aquele segmento, mais estreito que a ripa, e dava "nenhuma ripa coube"
- Ripado: selecionando um grupo com a forma dentro de outro grupo, as faces de dentro também são encontradas

## 1.55.3
- Ripado em superfície curva (cilindro, ilha com canto arredondado, parede curva): as faces da curva viram uma faixa só e as ripas se dividem igualmente pelo comprimento todo, com qualquer número de segmentos. Antes cada segmento recebia as suas ripas, que saíam amontoadas, com vãos diferentes, ou nem cabiam nos segmentos estreitos. Ripas deitadas dão a volta inteira na mesma altura

## 1.55.2
- Corrigido: depois da atualização sem reiniciar o SketchUp, o botão M ainda abria direto a marcenaria. Agora ele abre a central com todas as ferramentas na hora, e a marcenaria abre quando você escolhe ela lá

## 1.55.1
- O botão M da planê.mob abre sempre a central, com todas as ferramentas organizadas por assunto (marcenaria, detalhamento, ambiente, decoração, modelo e plugin). A marcenaria fica em destaque no topo e abre a janela do móvel só quando você escolhe ela (com um móvel selecionado, ela já abre nele para editar). O ? de cada ferramenta mostra como usar
- Na janela da marcenaria, o logo planê.mob no menu lateral volta para a central

## 1.55.0
- O botão da planê.mob agora abre a central com todas as funções (marcenaria, detalhamento, ambiente, decoração, horas…), em vez de ir direto para a marcenaria. Com um móvel selecionado, continua abrindo direto para editar; a marcenaria também fica em Extensões › planê.mob › Marcenaria
- Ripado na parede, forro ou painel com borda curva (arco, canto arredondado, rampa): as ripas sobem até a curva, cada uma cortada no formato da borda, com o recuo acompanhando o arco, em vez de parar em degraus

## 1.54.1
- Frente ripada com canto arredondado: as ripas agora seguem a curva do canto, em qualquer raio, sem o pedaço liso no meio. Ripas verticais dão a volta em leque com o mesmo espaçamento da frente, e as horizontais saem curvadas (MDF flexível ou maciço vergado). As ripas da curva entram na contagem de ripas do relatório

## 1.54.0
- Horas do projeto, dia a dia: o que você fez em cada trecho do dia (de que hora a que hora, em qual projeto, etapa, cena e móvel), a linha do tempo do dia, da semana e do mês, a janela do dia (primeiro e último sinal) e o tempo parado que não conta (almoço, reunião) separado. Tempo por cena e por ambiente ou móvel no projeto
- Prazos do projeto: marque as etapas (EP, AP, PE, DET ou as suas) e a data de cada entrega; a planê.mob conta os dias úteis sem os feriados nacionais, mostra o cronograma, a próxima entrega e as horas previstas contra as contadas
- Resumo do projeto ao abrir um arquivo que já tem horas (tempo dedicado, sua última vez aqui, hoje, por etapa, próxima entrega), com opção de desligar. Relatórios do projeto e do dia em PDF e planilha (abre no Excel)

## 1.53.1
- Autoteste do detalhamento: o céu azul do SketchUp era confundido com a peça de teste e o corte lateral saía "inconclusivo" e o lado padrão "ao contrário". Agora o teste tira céu e chão das fotos e só julga o lado padrão com imagem clara
- Acervo de decoração: o objeto guardado por último aparece primeiro, mesmo quando dois foram guardados no mesmo segundo

## 1.53.0
- Horas do projeto: a planê.mob conta sozinha o tempo em que você está mexendo no SketchUp (pausa quando você para) e separa em modelagem, marcenaria e detalhamento, somando o M00 com os M01, M02… da mesma pasta. A janela mostra o total, hoje, os últimos 7 dias, cada arquivo e o dia a dia; tem relatório completo para salvar em PDF e o botão mandar para a planê, que lança as horas no projeto do cliente. Fica em Extensões › planê.mob › Modelo e plugin › Horas do projeto, na central e no menu do painel

## 1.52.1
- Dobradiça da biblioteca encaixa no lugar: o caneco é achado mesmo quando o fabricante desenha em arcos ou em escala, o caneco fica no furo da porta e anda com ela, e a chapa e o braço ficam presos na face de dentro da lateral (antes o bloco saía para fora do móvel ou nem entrava)
- Furo do caneco a 4,5 mm da borda da porta (centro a 22 mm), como no desenho de detalhe; antes ficava a 22 mm da borda
- Basculante agora tem dobradiças no 3D (no alto, presas embaixo do tampo), com o bloco da biblioteca; o puxador vai na borda de baixo
- Bloco da biblioteca que não tem forma de perfil (kit de porta de correr com chapa de exemplo, par de corrediças) não é mais esticado como trilho ou corrediça: fica o desenho da planê.mob, com uma dica na conferência
- Empacotar o plugin (npm run empacotar) funciona no Windows só com o Node, sem Python nem zip

## 1.52.0
- Acervo de decoração: guarde quadros, vasos, tapetes, luminárias, o nome de feltro (qualquer grupo ou componente) para usar em qualquer projeto. Extensões › planê.mob › Decoração › Acervo de decoração (ou pela Central, ou o botão "acervo" na janela das ferramentas)
- Selecione o objeto, dê um nome, escolha a categoria (parede, quadros, objetos, piso, tapetes, luminárias, têxteis, mesas e pufes) e o estilo (minimalista ou maximalista) e guarde. Vários objetos juntos viram uma composição só
- Para usar: escolha no acervo, clique em colocar e depois no modelo: o objeto fica em pé no ponto clicado. Cada um aparece com miniatura e medidas, e "usados por último" mostra o seu histórico
- Guardar não muda nada no arquivo aberto; tirar do acervo não apaga o objeto dos projetos em que você já usou. Tudo fica no seu computador, na pasta da planê.mob

## 1.51.0
- Decoração, primeira parte: nome em letras de feltro. Extensões › planê.mob › Decoração › Nome em letras de feltro (ou pela Central, ou na janela das ferramentas, botão "nome")
- Escreva o nome, escolha a letra (reta, infantil, cursiva, clássica ou outra fonte do seu computador), a altura, a espessura do feltro e o espaço entre as letras, e clique na parede no meio de onde ele fica
- Cada letra é uma peça com a sua cor: uma cor só, duas alternadas ou colorido, nas cores de feltro da laís 3d. Ou a palavra inteira numa peça só, bom para a letra cursiva
- Para mudar depois, é só selecionar o nome: as opções voltam para a janela e "atualizar" troca no mesmo lugar (botão direito › Editar nome de feltro também abre)
- Autoteste confere se as letras 3D saem neste SketchUp

## 1.50.0
- Pranchas no LayOut: no arquivo do móvel (M01) com as cenas, Extensões › planê.mob › Detalhamento › Montar as pranchas no LayOut (ou pela Central). Sai um .layout A3 na pasta do móvel, com as vistas numa folha, os cortes na seguinte e a isométrica no fim, cada uma com o nome e a escala embaixo
- A escala é escolhida sozinha: a maior em que as vistas cabem juntas (1:10, 1:20, 1:25…); nada fica sobreposto nem para fora da folha
- O título da folha leva só o código e o nome do móvel (nada de dado do cliente), e nunca escreve por cima de um .layout que você já tenha: o novo sai com (2), (3)…

## 1.49.0
- Cotas internas nos cortes do M01: no corte lateral, o vão livre entre cada prateleira, a profundidade no corte e a das prateleiras mais rasas; no corte frontal, o vão livre de cada módulo, a largura total, a altura e o vão entre as prateleiras dentro de cada módulo
- Cada corte mostra só as cotas dele; fundo de gaveta e ferragens não contam como prateleira
- Autoteste confere as cotas internas no armário de teste

## 1.48.0
- Cotas no próprio móvel do M01, prontas para o LayOut: largura total e de cada módulo, altura, profundidade nas laterais e a altura de cada gaveta (do lado do gaveteiro)
- Móvel suspenso ganha a cota do piso até ele; balcão e aéreo no mesmo arquivo ganham a distância entre a bancada e o aéreo e a profundidade do aéreo
- Ripas cotadas alternando uma em cima e outra embaixo, com o vão entre elas: nada fica sobreposto, cada fileira de cotas tem a sua distância
- Cada vista mostra só as cotas dela (a isométrica e os cortes ficam limpos). As cotas vêm junto com as cenas; mexeu no móvel, use Extensões › planê.mob › Detalhamento › Refazer as cotas e atualize a referência no LayOut
- O corte frontal passa no balcão e no aéreo quando os dois estão no mesmo arquivo

## 1.47.0
- Puxador pelo tipo de móvel, no seu padrão: cava 45° nos balcões e gaveteiros, porta passante nos aéreos, perfil nas torres e no gabinete do lavabo, toque no rack. Vale para móvel novo; o móvel que você já fez continua com o puxador dele
- Trocar o tipo do móvel troca o puxador junto, a não ser que você tenha escolhido outro
- Nas regras das ferragens você muda o puxador de cada tipo de móvel
- Conferência técnica avisa quando o puxador encosta no da frente vizinha, e o Autoteste confere

## 1.46.0
- Corrediças pela tabela de regras: o plugin usa sempre o maior comprimento comercial que cabe na gaveta (250, 300, 350, 400, 450, 500 ou 550 mm), com 10 mm de folga no fundo. Vale para gavetas, gavetas internas, bandejas, sapateiras e calceiro
- Nas regras das ferragens você deixa só os comprimentos que você compra e muda a folga do fundo
- Conferência técnica explica quando a gaveta é rasa demais para a menor corrediça, e o Autoteste confere as corrediças de todos os móveis

## 1.45.0
- Dobradiças pela tabela de regras: até 90 cm de porta = 2, até 160 cm = 3, até 200 cm = 4 e acima = 5 (porta pesada ou larga ganha mais), sempre a 10 cm das pontas e as do meio distribuídas por igual
- Tipo da dobradiça pela montagem da porta: reta quando a porta cobre a lateral, curva na divisória e super curva na porta embutida
- As regras ficam num arquivo que você pode mudar: Extensões › planê.mob › Marcenaria › Regras das ferragens (ou pela Central). Apagar a sua cópia volta ao padrão
- Conferência técnica avisa porta alta com poucas dobradiças, e o Autoteste confere as dobradiças de todos os móveis

## 1.44.4
- Autoteste: texto do resultado das vistas e cortes mais claro

## 1.44.3
- Autoteste confere as vistas e cortes no seu SketchUp: num arquivo novo, monta um armário de teste, cria as cenas e confere pela imagem se cada corte mostra o lado de dentro (e avisa se precisar inverter). Desfaz tudo no fim

## 1.44.2
- Arquivo do móvel (M01, M02…): ao abrir o arquivo gerado, as 7 cenas de detalhamento agora aparecem sozinhas de verdade (antes não saíam no Windows)
- O M01 guarda o móvel inteiro da planê.mob: dá para abrir e editar o móvel pela planê.mob dentro do M01

## 1.44.1
- Móvel com fundo duplo (ilha, estante dupla face): o corte frontal não cai mais dentro da chapa do meio, passa no vão do módulo da frente, e o corte de trás passa no módulo de trás

## 1.44.0
- Vistas e cortes pensados para cada móvel: o plugin lê as peças e coloca um corte lateral no meio de cada módulo (o corte sempre passa dentro do móvel, curto ou comprido), um corte frontal por braço e, no móvel em L, a vista frontal de cada braço
- Na janela do detalhamento, o desenho do móvel visto de cima mostra onde passa cada corte: dá para ligar, mover, virar e acrescentar cortes, e marcar frente dos dois lados (ilha, estante dupla face) para ganhar a vista posterior e o corte de trás. O que você ajusta fica guardado no arquivo
- Central da planê.mob: todas as funções num lugar só, com ilustração, para que serve e como usar em até 3 passos, e busca. Abre pelo menu Extensões (que agora está separado em marcenaria, detalhamento, ambiente e modelo) e pelo menu de ferramentas do painel

## 1.43.0
- Gerar arquivo do móvel (M01, M02…; marmoraria P01, P02…): selecione os móveis no M00 e clique no botão novo da barra. Cada móvel vira um arquivo na mesma pasta, com o próximo número livre (o móvel da planê.mob fica com o mesmo código do projeto), e o móvel no M00 ganha o nome do arquivo. Gerar de novo atualiza o mesmo arquivo ou cria um número novo, você escolhe
- Ao abrir o arquivo gerado, as 7 cenas de detalhamento já aparecem: vista frontal, laterais, superior, corte lateral esquerdo, corte frontal e isométrica, todas paralelas. Se um corte sair do lado errado, inverter cortes

## 1.42.0
- Janela nova de ferramentas (botão ferramentas no painel ou menu Extensões): ripado na parede, forro com tabica, cortineiro e sanca, revestimento com paginação e estimativa de compra, copiar em grade (luminárias no forro, por exemplo) e faces e peso do modelo, para limpar e deixar o arquivo leve

## 1.41.1
- Rodapé não entra mais em paredes, pilares e caixas largas: o plugin confere se há material em cima de cada lado da aresta; e, colocando clicando, o rodapé vai sempre na face da parede que você está vendo

## 1.41.0
- Rodapé clicando: escolha o modelo, clique em colocar clicando nas paredes e vá clicando no pé de cada parede, até dentro de grupos; cada clique coloca um trecho, os cantos se ligam sozinhos e clicar de novo num trecho tira ele. Nada se perde se você clicar fora
- Ícones da barra um pouco maiores dentro do botão, com traço mais fino, e o m do botão principal mais delicado

## 1.40.2
- Ícones da barra menores e de traço fino; o botão principal ficou azul com o m rosé
- Janela do rodapé no mesmo visual da planê.mob: mesmos cartões, botões e chaves de ligar e desligar

## 1.40.1
- Rodapé com várias linhas de uma vez: os trechos ligados agora sempre olham para o mesmo lado do canto (se um deles sair trocado, ele segue os vizinhos)
- Editar rodapé funciona também clicando num trecho dele ou com o grupo aberto; e dá para inverter o lado de um rodapé já feito, marcando inverter o lado e clicando em atualizar

## 1.40.0
- Ícones novos na barra: o botão principal da planê.mob é o único colorido (abre tudo); os atalhos (editar móvel, abrir portas, relatório, furo no tampo, rodapé, atualizar) ficaram em traço fino e neutro, cada um com o desenho do que faz

## 1.39.1
- Barra de cima do desenho mais delicada: fundo mais leve e contorno fino rosé, com a dica em rosé

## 1.39.0
- Rodapé num grupo só, numa etiqueta só: os trechos que você vai fazendo entram no mesmo rodapé (e os cantos entre eles fecham); pintar o grupo troca a cor de todos de uma vez
- Rodapé editável: selecione o rodapé e abra a janela (ou clique direito, Editar rodapé) para trocar modelo, altura, espessura e acabamento de tudo de uma vez
- Quer rodapés separados, um por ambiente? Desmarque juntar no rodapé que já existe

## 1.38.1
- Rodapé refeito: dá para selecionar várias arestas, o piso inteiro ou as paredes de uma vez; os cantos (de dentro e de fora, como pilares) fecham sozinhos em meia-esquadria e cada trecho sai como peça separada
- O rodapé agora encosta na parede pelo lado do ambiente, sem entrar nela; se o piso passa por baixo da parede, ele é puxado para a face de dentro. Se ainda assim sair do lado errado, marque inverter o lado
- A metragem do rodapé conta o comprimento real das peças, já com os cantos

## 1.38.0
- Mais leve: abrir a janela não espera mais a internet, gerar o móvel não tira mais 4 fotos na hora (a prancha se atualiza alguns segundos depois) e a leitura do modelo ficou bem mais rápida em projetos grandes
- Mais seguro: se algo der errado ao gerar, o modelo volta como estava; a biblioteca não deixa mais componentes soltos no arquivo; abrir e fechar portas entra no desfazer de uma vez só
- Motor revisado: dobradiças, prateleiras, gavetas internas, calceiro, lixeira, pés, cooktop e recortes da pedra conferidos peça a peça, com aviso claro quando algo não cabe
- Chapas estimadas por material no orçamento (cada padrão conta as suas chapas)
- Ferramentas e janela agora ficam no botão ferramentas, no alto; o menu lateral mostra só as cinco etapas
- Desenho com cara de prancha: marcas de canto e selo com código, nome e medidas; faixa de etapas no painel
- Cancelar pergunta antes de fechar quando há mudanças não geradas; no modo completo, o relatório também mostra o orçamento e o plano de corte

## 1.37.0
- Marmoraria ganhou etapa própria (passo 3): pedra, borda, cuba, torneira, cooktop, acessórios e a lista de recortes, cada um no seu bloco, fora da etapa do móvel
- Menu lateral organizado: etapas em cima; ferramentas (furo no tampo, rodapé, biblioteca) e janela (tela cheia, modo, guia) separadas embaixo
- A janela abre e volta no tamanho que cabe na tela, centralizada; ocupar a tela toda agora é opcional, no botão tela cheia
- A janela de seus móveis ganhou o X para fechar (também fecha com Esc ou clicando fora)

## 1.36.0
- Fazer furo no tampo: posicione o seu bloco de cuba, torneira, cooktop ou válvula em cima da pedra, selecione e clique (barra, menu ou clique direito); o furo sai no lugar do bloco, sem interseccionar faces
- Torneira vai direto, com furo de 35 mm na base dela (não no meio da bica); dá para selecionar a cuba e a torneira juntas e furar as duas de uma vez
- Acha a pedra mesmo dentro do móvel ou de outro grupo, funciona com o bloco girado e só o tampo furado fica único

## 1.35.3
- Correção: o instalador baixado em cada atualização (cerca de 18 MB) era deixado na pasta temporária do Windows; agora é apagado depois de instalar, e as sobras das versões anteriores são limpas ao abrir o SketchUp

## 1.35.2
- Encaixar cuba no tampo: selecione o tampo e a cuba (ou o cooktop) e a pedra é recortada sem interseccionar faces e sem sobrar arestas; vale para tampo modelado à mão
- Escolha o tipo (embutir, sobrepor, sob a pedra, apoio ou cooktop), a aba, o raio dos cantos e o furo de torneira atrás

## 1.35.1
- Rodapé de parede, fora da marcenaria: selecione o piso (ou só as arestas) e escolha o perfil (reto, com friso, chanfrado, boleado ou dois frisos), a altura, a espessura e a cor; os cantos fecham e sai a metragem com as barras
- Mais leve: o 3D da janela gira em resolução reduzida e desenha completo ao soltar; a galeria de projetos prontos é calculada uma vez
- Muxarabi com mais de 300 furos por porta sai liso no SketchUp (os furos seguem na prancha e na lista), para não travar ao gerar

## 1.35.0
- Modo simples, o novo padrão: 4 passos (móvel, montar, acabamento e entregar), com o essencial na tela e o resto em "mais opções"; o modo completo continua no menu
- 12 projetos prontos para começar: cozinha, aéreo, torres, guarda-roupas, banheiro, rack, home office, lavanderia, criado-mudo e estante
- Montar a cozinha inteira: paredes em reta, L ou U, pia, cooktop, geladeira e torre quente; cria todos os módulos de uma vez e confere o triângulo de trabalho
- Orçamento automático (chapas, fita, ferragens, mão de obra e margem, com preços seus), com página para o cliente
- Lista de corte para Corte Certo e planilha completa para a marcenaria ou a CNC
- Novos detalhes construtivos nas pranchas: pedra com saia em meia-esquadria, cuba de embutir e fixação do aéreo

## 1.34.1
- Biblioteca pronta para os blocos dos fabricantes: cubas, torneiras, cooktops e eletros ganham categoria própria
- Na marmoraria, escolha a cuba, a torneira e o cooktop do fabricante (.skp): o bloco entra no tampo no tamanho real, e o recorte da pedra desconta a aba
- A legenda da prancha sai com o nome, a marca e o código do modelo

## 1.34.0
- Caderno do ambiente direto no plugin: planta-chave com M01, M02…, legenda de mobiliário, elevação do conjunto com os acabamentos e as pranchas de cada módulo, numeradas em sequência
- No caderno: clique em qualquer texto para editar, "+ nota" para escrever onde quiser, escolha a folha e quais módulos entram, e imprima ou salve em PDF
- Editar fora do SketchUp: "Salvar projeto para o site" leva todos os móveis para o editor no navegador; "Trazer projeto do site" atualiza cada móvel no lugar

## 1.33.0
- Marmoraria no tampo: 16 pedras, borda (reta, meia-esquadria com saia, boleada, chanfrada), saia e rodabancada
- Catálogo de cubas (embutir, sobrepor, dupla, gourmet, esculpida, louça, semiencaixe e de apoio) e de cooktops, com recorte na pedra
- Furo de torneira na bancada (ou torneira de parede), lixeira de bancada, tomada retrátil, passa-fio e dispenser
- Conferência acusa quando a cuba, o cooktop ou um acessório bate na marcenaria embaixo
- Planta com os recortes numerados e a legenda de cada um

## 1.32.0
- Catálogo com as texturas reais de 293 padrões de Arauco, Berneck, Duratex e Guararapes, separados por marca
- A prévia e o SketchUp usam a imagem do fabricante no tamanho real da chapa
- Imagens otimizadas: o plugin continua leve
- Cores rápidas da barra de cima e padrão inicial (Carvalho Hanover) com textura real

## 1.31.0
- Giratório de canto (meia-lua no canto reto ou três quartos no canto em L) no interior de balcão e aéreo
- Interior do guarda-roupa: prateleira deslizante, prateleiras de vidro, cabideiro basculante e tábua de passar retrátil
- Porta-toalhas de correr no balcão
- Porta escamoteável, que recolhe na lateral
- Veneziana (lamelas inclinadas num quadro) entre os modelos de ripado
- Folha com vão em arco ou oval e vidro por trás
- Passa-fio no topo do móvel

## 1.30.0
- Frente almofadada: almofadas com rebaixo usinado, em 1 × 1 até 2 × 4
- Borda em arco: cantos das frentes arredondados com o raio que você escolher
- Fechadura nas frentes de uma faixa
- Cava redonda (furo Ø 7 cm) entre os puxadores usinados
- Muxarabi com rasgos oblongos
- Divisória de joias para gaveta
- Biblioteca de fábrica com as peças dos arquivos enviados: dobradiça de pressão reta, puxadores perfil de alumínio e corrediça

## 1.29.0
- Criado-mudo já vem com nicho aberto em cima e duas gavetas
- Fechamento superior recuado (10 cm × 15 cm com um clique), estruturado com apoios sobre cada divisória
- Puxador usinado em recorte triangular: as duas portas formam um losango
- Sapateira deslizante no interior, com aba na frente e corrediças
- Gavetas internas com fresta de 1,5 cm entre elas, que serve de puxador
- Gaveta com 70 cm ou mais de largura sai com fundo de 9 mm; aviso se a frente tiver menos de 18 mm
- Correção: cantos arredondados ganham calço na lateral, e corrediças e dobradiças não raspam mais na curva

## 1.28.0
- Puxador usinado na frente (CNC): cava de canto, meia-oval ou recorte quadrado na junção das portas, e rasgo
- Cava em U, além da 45°, do rasgo reto e do perfil J
- Painel canelado usinado com os perfis de catálogo (Roma, Grappa, Milano, Asolo, Venezia, Firenze), na vertical ou horizontal
- Mais medidas prontas de ripado: 1,8 × 0,5, 1,8 × 1,8, 3,6 × 1,8 e lambri 15 × 1 cm
- Gaveta pelo uso: acessórios, roupas íntimas, camisetas, moletons, talheres ou panelas ajustam a altura sozinhos
- Tulha para roupa suja: a frente tomba para fora com o cesto junto
- Calceiro deslizante no interior do guarda-roupa
- Forno de embutir com respiro: grade de ventilação no rodapé, vão atrás e aviso dos 10 cm livres no fundo

## 1.27.2
- Muxarabi sobreposto: escolha qual camada fica na frente (horizontais ou verticais) e a espessura de cada camada (até 3 cm)
- Ripas horizontais com largura e espaço próprios, diferentes das verticais
- Chapa furada: espessura de 15, 18 ou 25 mm e aviso de que dentro dos furos fica o MDF cru

## 1.27.1
- Muxarabi em três tipos: ripas cruzadas (meia-madeira), ripas sobrepostas (verticais na frente, horizontais atrás) ou chapa furada na CNC
- Chapa furada com furo quadradinho ou redondinho, tamanho do furo e distância entre furos livres, com margem para a dobradiça

## 1.27.0
- Botão da planê.mob com um móvel selecionado: abre direto nele para editar
- Sem nada selecionado, a janela mostra os móveis do arquivo: clique para editar ou marque vários para gerar os relatórios de uma vez
- Ripado completo: sobre chapa, vazado (quadro com ripas e vão aberto) ou muxarabi (grade cruzada), na vertical ou horizontal
- Medidas de ripa prontas (1,5 × 0,5 até 10 × 0,6 cm), largura, espaço e espessura livres, e perfil reto, boleado, chanfrado ou meia-cana
- Correção: ao diminuir a largura do móvel, as colunas encolhem na proporção (nada de coluna negativa)
- Correção: portas em par só juntam colunas de uma porta cada (nenhuma porta fica sem onde fixar a dobradiça)

## 1.26.0
- Regras de quem faz marcenaria:
- Divisória dupla ao lado de gavetas: uma chapa recebe as corrediças e a outra as prateleiras e dobradiças (os parafusos não se encontram)
- Debaixo da pia não há fundo: o módulo da cuba leva só uma travessa estrutural atrás
- Gaveta que "fecha" no projeto mas fica minúscula na obra agora é erro (menos de 20 cm úteis de largura ou 7 cm de altura de caixa), com a explicação
- Porta-temperos estreito demais é erro (menos de 15 cm de vão) e há aviso quando o nível não comporta o frasco
- Ao trocar uma faixa para gavetas, a quantidade sai pela altura (sem gaveta rasa demais)

## 1.25.1
- Base conforme o móvel: aéreo é sempre suspenso (só a altura do piso); gabinete, criado-mudo e rack também podem ser suspensos
- Correção: coluna de portas de correr não se junta mais com a coluna de portas ao lado (as portas ficavam sem divisória para a dobradiça)
- Prateleira de até 1,20 m (portas em par) e porta até 2,45 m viram dica com a recomendação, em vez de aviso; acima disso continua aviso
- Base e topo mais longos que a chapa já saem divididos com emenda sobre uma divisória

## 1.25.0
- "Aplicar em todas as colunas": escolheu basculante (ou outro) numa faixa, um clique passa para a mesma faixa de todas as colunas
- Arraste a divisão entre duas colunas direto na vista frontal para mudar a largura; a largura de cada coluna aparece embaixo do desenho
- Divisórias com − e + na barra rápida (mesma largura total)
- Criar por módulos: + portas, + gavetas, + nicho ou + basculante acrescenta um módulo no fim e o móvel cresce; "−" tira o módulo selecionado e o móvel diminui

## 1.24.1
- Cada móvel mostra só as faixas que fazem sentido (aéreo: porta, basculante, nicho, correr, coifa/depurador, micro-ondas); "ver todas as opções" libera o resto
- Cabideiro e interior por módulos só no guarda-roupa (e no closet/personalizado); a barra rápida também segue o tipo do móvel
- Interior em Branco TX como padrão nos móveis novos (só as laterais aparentes no padrão escolhido)

## 1.24.0
- Móvel novo começa perguntando o ambiente e depois o móvel, com cartões ilustrados
- Vãos para eletros: lava-louças (45 ou 60 cm) e fogão de encaixe (60 ou 76 cm) até o piso, sem base; cooktop em cima de uma coluna do balcão; depurador (sem duto) além da coifa
- Nicho de geladeira já no tamanho de geladeira (duplex, duplex grande, side by side ou frigobar), com maleiro em cima
- Menos texto: as explicações ficam escondidas e aparecem no botão "dicas" de cada etapa ou no "?" de cada item

## 1.23.0
- Barra rápida em cima da prévia: largura, profundidade e altura direto ali; colunas com − e +; a coluna escolhida vira portas, gavetas, nicho ou correr com um clique, com a quantidade de gavetas e de portas ao lado
- Cor em um clique: amostras das frentes e da caixaria abrem uma paleta com os padrões mais usados e os últimos escolhidos, mais o catálogo completo e "caixa igual às frentes"

## 1.22.6
- Dobradiça do fabricante (.skp) de volta e no lugar certo: a planê.mob acha o caneco no bloco (o círculo de 35 mm) e encaixa ele no furo da porta, com o braço virado para a lateral, em qualquer posição que o fabricante tenha desenhado
- A parte do caneco vai com a porta e o resto do bloco fica preso na lateral; se o arquivo não tiver o caneco reconhecível, entra o desenho da planê.mob (base na lateral, caneco na porta)
- Dobradiça reta do fabricante volta a ser o padrão nos móveis novos

## 1.22.5
- Dobradiça como a de verdade: a base fica parafusada na lateral (não abre junto) e só o caneco vai com a porta; a de cima desce quando há travessa da cava
- A dobradiça .skp da biblioteca não é mais desenhada solta: o nome e a marca vão para a lista, e o desenho é sempre o da planê.mob
- Cabideiro de tubo oval 30 × 15 mm com suporte (flange) parafusado em cada lateral; aviso de suporte central em vão acima de 1 m
- Barra da sapateira livre das dobradiças

## 1.22.4
- Prévia 3D refeita com profundidade por pixel: nenhuma peça aparece por cima de outra que está mais perto (portas e gavetas abertas não parecem mais se atravessar)
- Clique numa porta ou gaveta abre; duplo clique leva para editar a coluna (sem abrir a porta antes)
- Botão de atualizar não fica mais cortado no pé do painel

## 1.22.3
- Portas abertas não se cruzam mais: porta com a dobradiça numa divisória abre até 90°; só a porta da ponta abre 155° ou 170°. As gavetas internas passam ao lado das portas abertas
- Número das cotas em cima da linha na prévia

## 1.22.2
- Guarda-roupa novo como é mais comum: portas na altura toda (sem o maleiro em cima), em pares, com gavetas embaixo e o interior variando de par em par (cabideiro + gavetas, vestidos longos com gavetas, gavetas + prateleiras)
- O resumo conta as gavetas internas e as folhas de correr

## 1.22.1
- Tipo de frente por faixa: cada faixa (e cada coluna) pode ser lisa, ripada, moldura, vidro ou palhinha; o tipo da etapa Frentes vale para as outras
- Prévia mostra a cor do vidro escolhido (fumê, bronze...)

## 1.22.0
- Frentes em duas cores: escolha a segunda cor em Acabamento e marque, faixa a faixa, quais frentes usam ela
- Canto cego em L: na coluna da ponta, a parte escondida atrás do outro balcão fica sem porta; a porta vai na parte visível com dobradiça de 165° e espaçador de 70 mm
- Aéreo de coifa: faixa com a coifa embutida (medidas editáveis), duto subindo pelo meio e furo no topo
- LED sob a bancada: perfil logo abaixo do tampo, com as frentes 30 mm mais baixas para a faixa de luz
- Tipos de cava: 45° usinada, rasgo reto ou perfil J de alumínio
- Organizador dentro da gaveta: divisórias para talheres ou grade 3 × 3
- Folga da corrediça conforme o modelo (FGV 12,7 mm, invisível 5 mm, editável na Minha biblioteca); a caixa da gaveta sai na medida certa para cada modelo
- Dobradiças contadas também pelo peso e pela largura da porta (porta larga ganha mais uma; aviso para porta muito pesada)
- Prancha da vista aberta com o nome de cada módulo do interior (gaveta, cabideiro, sapateira...)

## 1.21.1
- Madeira com o veio de cada família: carvalho (fio reto), freijó e louro (catedral), nogueira e escuros (faixas largas) e lineares; antes todos os padrões usavam o mesmo desenho só mudando a cor
- Veio contínuo nas frentes: cada porta e gaveta recebe o veio na posição real dela, como se fossem cortadas da mesma chapa, sem o desenho repetido em cada porta
- Móveis já gerados trocam para o veio novo ao clicar em atualizar móvel

## 1.21.0
- Interior por módulos atrás das portas: gavetas internas (com calço para a dobradiça), cabideiro alto, médio, baixo, infantil ou bebê, sapateira, prateleiras e maleiro, cada um com a altura recomendada e editável; combinações prontas (cabideiro + gavetas, cabideiro duplo, vestidos longos, sapateira, infantil)
- Mesclar colunas: o interior vira um só e as portas continuam (porta par), inclusive com maleiro em cima
- Portas de correr personalizadas folha a folha: MDF, vidro (com o tipo), reflecta ou espelho em quadro de alumínio, ou palhinha; puxador concha, perfil vertical, cava vertical ou sem puxador
- Cantos frontais arredondados (peça curva no canto) e tampo de pedra com os cantos arredondados
- Prévia 3D: arraste para girar, clique numa porta ou gaveta para abrir, duplo clique para editar a coluna
- Puxador vertical das portas altas a 110 cm do piso (ou na altura escolhida)
- Abertura da dobradiça: 110°, 155° ou 170° (automático: 155° na porta com gaveta interna atrás)
- Dobradiça do fabricante aparece só como o caneco na prévia; cota da planta em cima do desenho

## 1.20.0
- Portas de correr: novo tipo de faixa com 2, 3 ou 4 folhas (ou automático pela largura), trilho superior duplo com roldanas e guia inferior; a folha da frente corre de verdade por cima da de trás
- Colunas vizinhas com portas de correr viram um só conjunto: as folhas passam por cima das divisórias, que ficam atrás segurando as prateleiras; botão para aplicar em todas as colunas
- Kit de porta de correr da biblioteca (RO21) no lugar do trilho desenhado
- Pranchas com o símbolo de correr na vista frontal e na legenda, e detalhe construtivo do trilho
- Móvel novo já usa as ferragens que vêm com a planê.mob: corrediça FGV 350, corrediça invisível e dobradiça reta (escolhendo "Padrão", volta ao desenho da planê.mob)

## 1.19.0
- Ferragens que vêm com a planê.mob: corrediças telescópicas (com amortecedor 350 e 45 mm), corrediça invisível, dobradiça reta, dobradiça invisível, perfil puxador Leo M13, puxadores, porta-temperos, lixeiras (Masutti e cesto duplo), kit de porta de correr e a coleção de ferragens; baixadas uma vez na primeira vez que você abre a etapa Ferragens
- As ferragens do fabricante funcionam: na corrediça, o perfil junto da lateral fica no móvel, o do meio anda a metade e o de dentro sai com a gaveta; na dobradiça, a base fica na lateral e o braço gira com a porta
- Bonecos de escala e logotipos que vêm junto nos arquivos ficam de fora automaticamente

## 1.18.0
- Janela repaginada: menu flutuante à esquerda com cantos arredondados, prévia num palco central e painel flutuante à direita, tudo na identidade da planê
- Mais simples: cada etapa mostra só o essencial; o resto fica em "configurações avançadas", que abre quando você precisar (e lembra a escolha)
- Ações sempre à mão no pé do painel: conferência, relatório e gerar móvel
- Vista interna: no lugar do desenho do sifão, a área livre reservada para sifão e registros (com o furo, quando houver)
- Biblioteca mais enxuta: cartão "+ anexar .skp" junto dos modelos e ajustes de posição só quando a peça entra virada
- Cores só da paleta planê (sem verde nem vermelho)

## 1.17.0
- Menu lateral com as etapas na ordem (móvel, montagem, frentes, ferragens, acabamento, relatório) e a etapa Ferragens separada das Frentes
- Minha biblioteca: anexe puxadores, corrediças, dobradiças, porta-temperos e lixeiras do fabricante (.skp), um arquivo, uma pasta inteira ou o componente selecionado no modelo; busca por nome, marca ou medida, e o móvel usa a peça real
- Texturas próprias: anexe a imagem (ou uma pasta inteira) e ela vira um botão de pasta no seletor de materiais, com o tamanho real ajustável
- Frentes com tela ou palhinha (quadro de MDF de 70 mm) e mais vidros: incolor, fumê, bronze, reflecta, jateado e espelho
- Vista interna na prévia: veja prateleiras, divisórias, gavetas e o sifão sem as frentes
- Prateleiras na altura que você escolher, divisória interna atrás das portas e fundo da cuba com furo para o sifão
- Gavetas mostram a altura de cada frente e a faixa recomendada, com campo para fixar ou voltar para automática
- Perfil puxador alinhado com a frente (a chapa desconta a altura do perfil), sem sobra para fora
- Isométricas fechada e aberta na mesma posição, em projeção paralela
- "Gerar móvel" e "Gerar relatório" são botões separados; a atualização só é procurada ao abrir a janela da planê.mob
- Portas em par como padrão (divisória a cada par); a torre saiu do banheiro e da lavanderia

## 1.16.1
- Pranchas sem texto encavalado: plano de corte com nome e medida que cabem em cada peça, chamadas com espaço entre as linhas, balões, cota da cuba e eixo hidráulico em faixas separadas
- Ajuste final automático: se algum texto ainda encostar em outro, ele é afastado para o lugar livre mais perto (as cotas não saem do lugar)
- Verificador de sobreposição nos testes: nenhuma versão sai com texto em cima de texto

## 1.16.0
- Primeiro o ambiente (cozinha, sala, quarto, escritório, banheiro, lavanderia, closet), depois só os móveis daquele ambiente; "ver todos os tipos" quando precisar
- Móveis novos: rack, escrivaninha (vão livre para as pernas e travessa de fundo), criado-mudo e torre de geladeira
- Corrediça telescópica com os 3 perfis reais em "C" (fixo na lateral, intermediário que anda a metade, interno na gaveta), encaixados sem se tocar e com 12,5 mm de folga
- Corrediça oculta com trilho fixo em "L" e trilho móvel em "U" sob a gaveta; caneco da dobradiça redondo (Ø 35 mm)
- Avisos com o porquê e o limite recomendado: gaveta abaixo de 30 cm ou acima de 90 cm, porta estreita ou larga, porta alta, basculante pesado, prateleira com vão grande, aéreo baixo ou fundo, balcão raso, guarda-roupa raso
- Modo leve (aba Detalhes) para projetos grandes, sugerido sozinho acima de 600 peças
- Fotos do relatório em JPEG: bem mais leves para a janela e para o arquivo
- Prévia 3D mais fiel (peças não aparecem mais por cima de outras)

## 1.15.0
- Antes de abrir o navegador, a planê.mob pergunta: "abrir no navegador" ou "depois"; a prancha fica salva e o botão "Abrir prancha salva" (aba Relatório) abre quando você quiser
- Balcão novo vem com 3 gavetas no gaveteiro (4 só em balcões mais altos): a gaveta de cima não fica rasa demais com puxador cava

## 1.14.0
- O plugin agora se chama planê.mob, da família planê (o logo continua o mesmo)
- Menus, janelas, pranchas e avisos com o nome novo; materiais e tags novos começam com "planê.mob ·" (móveis antigos mantêm os nomes até serem editados)
- O menu com o nome novo aparece depois de reabrir o SketchUp

## 1.13.0
- Prancha ligada ao móvel: depois de gerar o relatório uma vez, ao editar e atualizar o móvel a prancha aberta no navegador se redesenha sozinha (com fotos novas), mantendo cores, logotipo e dados do carimbo
- Botão "Atualizar prancha" na aba Relatório e no menu Extensões → marcê
- No painel do editor de pranchas, um indicador mostra se a prancha está ligada ao móvel

## 1.12.0
- Autoteste (Extensões → marcê → Autoteste): gera 23 tipos de móvel no seu SketchUp, confere peças, portas e gavetas, faces, medidas, materiais, etiquetas, abrir/fechar, edição, fotos, relatório e lista de peças, e desfaz tudo no fim; botão para copiar o resultado
- Fotos do relatório com a proporção da janela do SketchUp: móvel comprido não sai mais cortado
- Editar um móvel que virou componente e foi copiado mexe só naquela cópia
- Os nomes das peças não ganham mais "#1" a cada edição
- Relatório abre certo em pastas com acento e em pastas de rede no Windows
- Abrir e fechar portas e gavetas entra no Ctrl+Z; digitar os dados do projeto não enche mais o Ctrl+Z
- Detecção da cuba certa mesmo com o móvel dentro de outro grupo
- Se nenhuma peça puder ser desenhada, nada fica pela metade (o volume volta)
- Menus não duplicam depois de atualizar

## 1.11.0
- Tamanho da folha editável no editor de pranchas: A4 a A0 ou personalizada (largura e altura em mm), deitada ou em pé
- Carimbo, margens e textos se ajustam ao tamanho da folha; detalhes construtivos reorganizam as colunas conforme o formato

## 1.10.1
- Simbologia virou "legenda": coluna estreita no alto, à direita da prancha, com ícones e textos pequenos; as vistas ganham o espaço

## 1.10.0
- O relatório agora abre no navegador como um editor de pranchas: painel ao lado com folha, cores da prancha (principal e destaque), unidade e cores da cota (linha e número), logotipo, dados do escritório e do projeto, notas do carimbo e quais pranchas entram
- A prévia atualiza na hora e tudo fica salvo no navegador: o escritório e o logotipo valem para os próximos relatórios; os dados do projeto ficam guardados por arquivo
- Exportar e importar a configuração (arquivo .json) para levar a mesma identidade a outro computador
- A aba Relatório do plugin ficou enxuta: só o botão do editor, o CSV e o código do móvel (o plugin fica mais leve)

## 1.9.0
- Pranchas de "vistas e cortes" montadas sozinhas: vista frontal, corte frontal, planta baixa, vista lateral e cortes A, B, C na mesma escala, juntando o máximo de vistas por prancha (a maior escala que couber)
- Planta baixa com as linhas de corte A-A, B-B, C-C (traço-ponto, letras e setas)
- Legenda de todas as vistas sempre no mesmo lugar: desenho centralizado e título logo abaixo, alinhado à esquerda do desenho
- Cota com duas cores: a da linha e a do número (na aba Relatório e na barra do relatório aberto); unidade em cm, metros ou mm
- Textos dentro de nichos estreitos diminuem para caber

## 1.8.0
- Corrediça telescópica de verdade (46 × 12,7 mm): perfil fixo na lateral do móvel e perfil móvel na gaveta, com a folga de 12,5 mm aparecendo dos dois lados
- Gaveta interna corrigida: fica presa nas laterais do móvel, atrás da frente do gavetão, abre junto com ele e para antes da frente (não atravessa mais o gavetão)
- Porta-temperos e fruteira com quadro aramado, montantes, trilhos e cestos de varão com borda; lixeira com base aramada e cestos com aba
- Detalhes construtivos com desenho próprio do marcê (D1, D2...): corrediças, dobradiça de caneco, todos os puxadores, LED, rodapé, pés, fixação suspensa, fundo em rasgo, prateleira em pino, porta-temperos, lixeira, ripado, moldura e vidro
- Prancha nova "detalhes construtivos" com todos os detalhes do móvel
- Nicho de geladeira: vai até o piso, sem base nem rodapé, com conferência das folgas (2 cm de cada lado e 5 cm em cima); composição "torre de geladeira + torre quente"
- Chamadas escritas na vista interna: vão do sifão da cuba, nichos de forno, micro-ondas e geladeira, fita de LED
- Planta de marcenaria: o marcê fotografa a planta do modelo e marca cada móvel com o código; planta de localização na prancha 01
- Cada móvel novo recebe o próximo código livre (M01, M02...)
- Móvel alto: vista frontal e vista interna lado a lado
- Editar o móvel não acumula mais componentes velhos de aramado no arquivo

## 1.7.0
- Prancha nova "vistas frontais": vista frontal colorida e vista frontal interna (sem as frentes), na mesma escala
- A vista interna mostra prateleiras, caixas de gaveta, dobradiças, corrediças e cestos, com os vãos livres cotados por dentro
- Prancha "vistas laterais": vista lateral externa e as vistas laterais internas (cortes) de cada tipo de coluna, com a simbologia
- Cotas em centímetros com uma casa (80,0 · 56,7), como nos detalhamentos executivos; dá para voltar para metros ou mm
- Código do móvel (M01, M02...) no selo da isométrica e no topo das pranchas (aba Relatório)
- Detalhe de iluminação com linhas de chamada: driver dentro do armário, fiação, fita no perfil e afastamento da parede
- Títulos das vistas no padrão dos detalhamentos: nome sublinhado e escala em itálico

## 1.6.0
- Nova prancha 01 de detalhamento, no formato dos detalhamentos de escritório: isométrica fechada e aberta, vista frontal colorida com cotas e corte da coluna principal
- Títulos das vistas numerados (01, 02...) com a escala de cada desenho
- Detalhes em círculo, sem escala: puxador (cava, perfil, passante, alça, botão, testeira, toque), frente ripada, moldura ou vidro, perfil de LED e base (rodapé, pés ou suspenso)
- Amostras dos MDFs em círculo, com marca e onde cada um é usado
- A isométrica aberta é fotografada no SketchUp com portas e gavetas abertas (e tudo volta como estava)

## 1.5.0
- Nova aba "detalhes": tipo de frente (lisa, ripada, moldura ou vidro canelado) com cartões ilustrados
- Ripado com largura, espaçamento e espessura das ripas; as ripas entram na lista de peças
- Puxadores novos: barra longa, botão, perfil 45° (testeira) e porta passante
- Iluminação: fita de LED em perfil de alumínio sob o móvel ou nas prateleiras dos nichos, na frente, no meio ou no fundo, embutida ou sobreposta, com temperatura de cor (2700K a 6000K); fonte calculada nas ferragens
- Ilustrações nas opções de montagem, base, fundo, divisórias e corrediças; ícones de status desenhados
- Vista 3D da janela mais fiel (ripas e peças finas aparecem na ordem certa)
- Pranchas mais fáceis de ler: colunas numeradas (C1, C2...) na vista, na planta e nos detalhes
- Cortes laterais de cada tipo de coluna, em escala, com cotas
- Quadro de simbologia explicando cada traço da prancha
- Detalhe do perfil de LED (rasgo, perfil, difusor e distância da borda)

## 1.4.0
- Relatório em pranchas A4, A3, A2, A1 ou A0 (deitadas), com carimbo em todas as folhas
- Vista frontal e planta em desenho técnico, na escala real (1/10, 1/20, 1/25, 1/50…), com cotas no padrão ABNT
- Na barra do relatório: troque folha, visual (identidade marcê ou neutro), unidade das cotas e cor da cota
- Aba Relatório: dados do projeto (cliente, obra, etapa, revisão) salvos no arquivo e carimbo do escritório com logo
- O relatório salvo abre sozinho em qualquer computador (fontes e desenhos embutidos)

## 1.3.2
- Depois de um Ctrl+Z, "Gerar" volta a criar o móvel no volume (antes ia para a origem)
- O móvel é sempre criado no nível do modelo, mesmo com um grupo aberto em edição
- Detectar cuba usa a altura real do móvel (aéreos e torres)
- O atualizador confere se a versão nova foi mesmo instalada e não trava o SketchUp sem internet
- Animação de abrir/fechar nunca fica presa; falhas não deixam componentes soltos no arquivo
- Lista de peças do projeto exporta mesmo se um móvel estiver com dados corrompidos

## 1.3.1
- Abrir/fechar portas e gavetas: o destaque não some nem é cortado ao dar zoom e fica no lugar certo
- Fim do "pisca-pisca" no zoom: caneco da dobradiça e cestos aramados sem faces sobrepostas
- Gavetas com puxador cava não batem mais na travessa da cava nem nas travessas entre gavetas
- Corrediça oculta desenhada embaixo da gaveta; prateleira fixa para no fundo encaixado
- O Ctrl+Z não desalinha mais portas abertas
- Editar o móvel não acumula componentes velhos no arquivo
- Volume dentro de grupo aberto: o móvel sai na posição certa; botão direito não mexe na seleção
- Relatório abre certo mesmo com acentos e espaços no caminho da pasta

## 1.3.0
- Botão "?" ao lado de cada opção: explica para que serve, como usar e dá uma dica de marcenaria
- Botão "?" no topo da janela com o passo a passo "como usar o marcê"
- O passo a passo abre sozinho na primeira vez que você usa o marcê

## 1.2.0
- Aviso bonito quando tem versão nova, com "atualizar agora" ou "depois"
- Depois de atualizar, aparece "marcê atualizado" com a lista do que mudou
- O aviso de novidades aparece uma vez por versão (também na janela principal)

## 1.1.0
- Botão "Atualizar marcê" (barra, menu e rodapé da janela): baixa a versão nova e instala sem reinstalar
- Aviso automático de versão nova ao abrir o SketchUp (uma vez por dia)
- A janela reabre já na versão nova, sem perder o que estava na tela

## 1.0.0
- Primeira versão: móvel a partir do volume, frentes clicáveis, gavetas com gaveta interna, aramados, lixeira, arcos, conferência técnica, relatório executivo e lista de peças
