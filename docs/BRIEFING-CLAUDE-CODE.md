# Briefing para o Claude Code · ecossistema laís 3d

Dona: Laís Vieira (laís 3d · @lais_3d · lais3d.com.br). Escreve informal e rápido: entenda a intenção e entregue pronto, sem fazer muitas perguntas.
Tudo em português do Brasil, simples e sem termo técnico. Ela quer que tudo seja **muito personalizado, único, bonito e que funcione de verdade**.

As referências estão no PC da Laís em `Downloads\plane-mob\referencias\` (e no projeto "Laís · Laís 3D" do Claude):
- `story-01…12.png`: prints dos stories de outra profissional que mostram ORNA (decoração por IA dentro do SketchUp), LIA (render por IA), MODÊ (modelagem de marcenaria/marmoraria) e DETTA, todos integrados.
- `fabrica-de-conteudo-video.mov` + `fabrica-de-conteudo-quadros.jpg`: vídeo de uma "Fábrica de Conteúdo".
- `fabrica-v1-index.html`: a v1 da fábrica da Laís, que já funciona como app no Claude.

⚠️ **Inspiração não é cópia.** Não usar nomes, logos, telas ou textos dessas marcas. Criar com identidade própria: planê.mob nos plugins, laís 3d na fábrica.

---

## Regras gerais (valem para tudo)
- O SketchUp 2027 dela no Windows dá BugSplat e o LayOut trava:
  - toda mudança no modelo fica dentro de `start_operation` / `abort_operation`
  - nada de operação longa travando a interface
  - nunca testar no arquivo de cliente
- Nunca mostrar carimbo, nome, endereço ou dado de cliente em imagem ou texto gerado.
- Nomes de arquivo padrão, iguais em tudo: cliente + projeto (ex.: "M04 - Balcão cozinha", "TCC II - Cláudio Castro - Arena Poty").
- Identidade laís 3d:
  - cores: creme #f5f2ee, azul-petróleo #3e4d59, rosé #d1ada4, rosé escuro #ab8e86, rosé claro #e1cac4, texto #334049; terracota só em detalhe
  - Poppins nos textos; The Seasons itálico só na palavra de destaque do título
  - cantos arredondados, foto em arco, faixa rosé com linha mais escura em cima e embaixo, fechamento em azul-petróleo
  - fundo claro, nunca escuro
  - nenhum título quebrado em duas linhas e nenhuma imagem com espaço sobrando
- Plantas humanizadas sempre com fundo transparente, sem caixa branca, tudo proporcional.

---

## 1. planê.mob (plugin principal de SketchUp)
Repositório: **github.com/arqlais/plugins**. Instalado em `%APPDATA%\SketchUp\SketchUp 2027\SketchUp\Plugins\marce` (versão 1.41.1), com atualização automática pelo `versao.json` do GitHub (`marce/atualizar.rb`).
A cópia em `Downloads\plane-mob\plugins` está desatualizada (1.27.2): use o GitHub.

### 1a. Gerador de M01 (já feito, falta testar e lançar)
- ✅ FEITO na 1.43.0 (`detalhar.rb`). Falta só a Laís testar no SketchUp.
  - Backup do `main.rb` original: `Downloads\plane-mob\backup`.
- O que faz:
  - gera M01, M02… a partir dos móveis selecionados no M00, na mesma pasta e com o próximo número livre; marmoraria vira P01… e vai para a pasta `Marmoraria`, se existir
  - mantém o grupo e os atributos `marce` (o móvel continua editável no planê.mob dentro do M01) e grava o vínculo no M00 (`marce_m01`)
  - ao abrir o M01, cria 7 cenas paralelas: vista frontal, lateral esquerda, lateral direita, superior, corte lateral esquerdo (olha para o mesmo lado da vista lateral esquerda), corte frontal e isométrica
  - tem o botão "inverter cortes"
- **Tarefa:**
  - levar `m01.rb` + `icons/m01.svg` + as 3 linhas do `main.rb` para o repositório
  - colocar `m01` em `Atualizar::ARQUIVOS`
  - ajustar ao estilo do código
  - testar
  - lançar uma versão nova (1.42.0) com CHANGELOG

### 1b. Ferragens (hoje instáveis: põe ferragem errada)
- Trocar o cálculo por uma **tabela de regras** em JSON (`ferragens_fabrica.json` já existe) mais **componentes prontos com ponto de encaixe**. Exemplos de regra:
  - profundidade da gaveta → tamanho da corrediça
  - altura da porta → quantidade de dobradiças
  - tipo de puxador por móvel
- Uma função por vez: primeiro dobradiças, depois corrediças, depois puxadores. Cada uma com autoteste em 3 móveis padrão (gaveteiro, armário de porta, aéreo).

### 1c. Detalhamento automático (estilo "DETTA", com identidade própria)
- A partir do M01, preparar as pranchas para o LayOut:
  - cotas no móvel (não na viewport)
  - cada gaveta cotada
  - distância entre bancada e aéreo
  - ripas com cotas alternadas (uma em cima, outra embaixo)
  - nada sobreposto, principalmente a iluminação
- Atualizar as referências antes de cotar. Os cortes sempre passam no móvel baixo e no aéreo.

### 1d. Decoração por IA (estilo "ORNA", com identidade própria)
Painel dentro do SketchUp com abas **criar · decorar · acervo · histórico**:
- **criar:** da imagem (ou de uma pasta do Pinterest) para um objeto 3D (componente .skp com tamanho real e material).
- **decorar:**
  - biblioteca por categoria (parede, quadros, objetos, piso, tapetes, luminárias, têxteis, mesas e pufes)
  - aplica no ambiente aberto
  - "variações A/B/C" do mesmo ambiente com decorações diferentes
  - **nome personalizado** (letras de feltro/tecido editáveis em texto e cores)
  - blocos dinâmicos para alterações
  - estilos minimalista e maximalista
- **acervo:** os objetos gerados ficam salvos e reutilizáveis.
- Modelo de cobrança da IA: BYOK (a pessoa usa a própria chave), como no LAVI APP.

### 1e. Render por IA (estilo "LIA", com identidade própria)
Abas **cena · resultado · editar · vídeo · 360 · lote**:
- antes/depois com slider
- salvar render
- "salvar material ID"
- gerar moodboard
- gerar close-ups com a mesma iluminação
- exportar print e vídeo
- Usa o método dela: print do SketchUp → prompt EN+PT → Nano Banana no Magnific (ver as skills render-magnific e agentes-render-ia).
- **Integração:** modelagem planê.mob → decoração → render → detalhamento, tudo passando pelo mesmo móvel e pelo mesmo arquivo.

---

## 2. Fábrica de conteúdo (laís 3d)
A v1 já existe como app no Claude: "Fábrica de conteúdo · laís 3d" (o código está em `referencias/fabrica-v1-index.html`).
- **O que a v1 faz:**
  - projetos com fotos
  - a IA olha as fotos e sugere pautas
  - carrossel 4:5 na identidade (capa com foto em arco, slides de conteúdo, fechamento azul-petróleo)
  - legenda + hashtags
  - roteiro e vídeo do reel 9:16
  - fila de aprovação (rascunho → aprovado → postado)
  - aba "marca", que permite outra pessoa usar com a marca dela
- **O que a versão completa deve ter** (ver o vídeo de referência):
  1. "você envia as fotos, a fábrica sugere pautas": até 20 ideias por projeto, com pergunta-gancho ("por que uma escada curva?", "o que você vê quando senta?")
  2. carrosséis no estilo da marca, com vários modelos de layout e editor visual (arrastar foto, trocar layout, mudar texto)
  3. "seu áudio vira um reel narrado": grava ou sobe o áudio, transcreve, corta as cenas no ritmo da fala, coloca as legendas na tela e exporta MP4 com o áudio
  4. "30 a 40 min por semana para revisar e aprovar": painel semanal ("aprove os conteúdos da semana", contadores para aprovar / para escolher / para agendar, botão "começar a maratona")
  5. agendamento no Instagram pelo **Metricool** (conector já ligado na conta dela), sempre como rascunho para revisão, nunca publicar direto
  6. calendário editorial com 3–4 posts por semana
  7. multi-marca: a Laís usa e pode vender o acesso para outros escritórios
- **Onde construir:**
  - continuar como app no Claude (mais rápido, já tem IA, banco e upload), ou
  - virar web app próprio (Next.js + Vercel, como o LAVI APP), integrado ao site lais3d.com.br e à planê
  - decidir pelo que der o melhor resultado e explicar a decisão para ela em 2 linhas

---

## Ordem de trabalho
1. Lançar o gerador de M01 no planê.mob (1a), testado.
2. Ferragens por tabela (1b).
3. Fábrica de conteúdo completa (2).
4. Detalhamento automático (1c).
5. Decoração por IA (1d) e render por IA (1e), integrados.

Em cada etapa: mostrar o plano curto antes, fazer, testar, mostrar prévia (print ou vídeo) e só então lançar.
