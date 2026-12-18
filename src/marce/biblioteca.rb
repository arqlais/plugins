# planê.mob — minha biblioteca de ferragens (puxadores, corrediças, dobradiças...)
#
# Cada pessoa monta a própria biblioteca com arquivos do SketchUp (.skp): anexa um arquivo, uma pasta
# inteira ou o componente selecionado no modelo. Os arquivos ficam copiados na pasta de configurações
# (marce/biblioteca), com uma ficha em biblioteca.json (nome, marca, categoria, medidas e miniatura).
#
# Na geração, a peça do motor que tem "biblio" vira uma instância do componente do arquivo, encaixada
# na caixa calculada pelo motor: o eixo mais comprido do componente vai no eixo mais comprido da caixa
# (e assim por diante). "esticar" ajusta só o comprimento (perfil, corrediça); "real" mantém o tamanho
# do fabricante e centraliza. Se o arquivo sumir, a peça volta a ser desenhada pelo motor.
require 'digest'

module ArqLais
  module Marce
    module Biblioteca
      CATEGORIAS = %w[puxador corredica dobradica aramado correr cuba torneira cooktop eletro outro].freeze
      @cache = {} unless instance_variable_defined?(:@cache)

      module_function

      def pasta
        dir = File.join(Util.pasta_usuario, 'biblioteca')
        Dir.mkdir(dir) unless File.directory?(dir)
        dir
      end

      def arquivo_fichas
        File.join(pasta, 'biblioteca.json')
      end

      def itens
        return [] unless File.exist?(arquivo_fichas)
        lista = Util.ler_json(File.read(arquivo_fichas, encoding: 'UTF-8'))
        lista.is_a?(Array) ? lista : []
      rescue StandardError
        []
      end

      def gravar(lista)
        tmp = arquivo_fichas + '.tmp'
        File.open(tmp, 'wb') { |f| f.write(Util.json(lista)) }
        File.rename(tmp, arquivo_fichas)
      end

      def item(id)
        itens.find { |i| i['id'] == id.to_s }
      end

      def caminho(it)
        File.join(pasta, it['arquivo'].to_s)
      end

      # lista para a janela; a miniatura vai como endereço do arquivo (não lê e reenvia todas as imagens a cada vez)
      def para_janela
        itens.map do |i|
          png = File.join(pasta, i['id'].to_s + '.png')
          mini = File.exist?(png) ? "#{Texturas.url(png)}?v=#{File.mtime(png).to_i}" : nil
          i.merge('mini' => mini, 'existe' => File.exist?(caminho(i)))
        end
      end

      def novo_id
        "b#{Time.now.strftime('%y%m%d%H%M%S')}#{rand(1000).to_s.rjust(3, '0')}"
      end

      def adivinhar_categoria(nome)
        n = nome.to_s.downcase
        # marmoraria e eletros (catálogos Deca, Tramontina, Franke, Docol...)
        return 'cuba' if n =~ /\bcuba|\bpia\b|lavat[óo]rio|tanque/
        return 'torneira' if n =~ /torneira|misturador|monocomando|bica\b|ducha/
        return 'cooktop' if n =~ /cooktop|cook top|fog[ãa]o|indu[çc][ãa]o/
        return 'eletro' if n =~ /forno|micro.?ondas|lava.?lou[çc]as|geladeira|refrigerador|coifa|depurador|adega/
        return 'corredica' if n =~ /corredi|trilho|tandem|telesc/
        return 'dobradica' if n =~ /dobradi|caneco|articulador/
        return 'correr' if n =~ /correr|deslizante/
        return 'aramado' if n =~ /tempero|lixeira|cesto|aramad|fruteira|organizador/
        return 'puxador' if n =~ /puxador|pux|alça|alca|perfil|botão|botao/
        'outro'
      end

      # medidas (mm) do componente, da maior para a menor
      def medidas(defi)
        b = defi.bounds
        [b.width, b.height, b.depth].map { |v| v.to_mm.round(1) }.sort.reverse
      end

      # carrega um .skp como definição; diz se ela já existia no modelo antes (para não apagar a da pessoa)
      def carregar(model, arq)
        antes = model.definitions.to_a
        defi = model.definitions.load(arq)
        [defi, antes.include?(defi)]
      end

      # carregar e preparar uma ferragem mexe no modelo (definições internas do fabricante, undo);
      # tudo que importa fica gravado em disco, então desfaz no fim e o arquivo da pessoa não engorda
      def sem_mexer_no_modelo(model)
        model.start_operation('planê.mob: biblioteca', true)
        yield
      ensure
        model.abort_operation
      end

      def descartar(model, defi, existia)
        return if existia || !defi || !defi.valid? || !defi.instances.empty?
        model.definitions.remove(defi) if model.definitions.respond_to?(:remove)
      rescue StandardError
        nil
      end

      # partes de primeiro nível de um arquivo (componentes e grupos), para escolher quando há várias
      def partes_de(defi)
        defi.entities.select { |e| e.is_a?(Sketchup::ComponentInstance) || e.is_a?(Sketchup::Group) }
      end

      def nome_parte(e, k, base = nil)
        n = e.name.to_s
        n = e.definition.name.to_s if n.empty? && e.respond_to?(:definition)
        n = (base ? "#{base} · parte #{k + 1}" : "parte #{k + 1}") if n.empty? || n =~ /\A(Grupo|Group|Agrupar|Componente|Component)#?\d*\z/i
        n
      end

      # bonecos de escala que vêm nos modelos do 3D Warehouse, logotipos e marcas d'água não são ferragem
      EXCLUIR = /helen|chris|susan|derrick|sang|lisa|steve|person|pessoa|figura|escala|logo|marca d.?água|watermark/i.freeze

      def def_de(e)
        e.respond_to?(:definition) ? e.definition : e.entities.parent
      end

      def parte_util?(e)
        return false if "#{e.name} #{def_de(e).name}" =~ EXCLUIR
        b = e.bounds
        [b.width, b.height, b.depth].min.to_mm >= 0.5 # chapado (imagem/logotipo) fica de fora
      end

      # definição só com as partes úteis (se o arquivo tiver boneco de escala ou logotipo junto)
      def definicao_limpa(model, defi, nome)
        partes = partes_de(defi)
        boas = partes.select { |e| parte_util?(e) }
        return defi if boas.length == partes.length || boas.empty? || defi.entities.grep(Sketchup::Face).any?
        nova = model.definitions.add(nome.to_s.empty? ? 'ferragem' : nome.to_s)
        boas.each { |e| nova.entities.add_instance(def_de(e), e.transformation).material = e.material }
        nova
      end

      # Anexa um arquivo .skp. Se ele tiver várias peças soltas (ex.: puxador + logotipo), devolve as
      # partes para a pessoa escolher em vez de anexar tudo junto.
      def anexar_arquivo(arq, categoria = nil, escolher: true)
        model = Sketchup.active_model
        defi, existia = carregar(model, arq)
        raise 'o arquivo não tem nenhum desenho' unless defi && defi.valid?
        partes = partes_de(defi)
        soltas = defi.entities.grep(Sketchup::Face).length
        if escolher && partes.length > 1 && soltas.zero?
          lista = partes.each_with_index.map do |e, k|
            { 'indice' => k, 'nome' => nome_parte(e, k), 'medidas' => medidas(e.respond_to?(:definition) ? e.definition : e.entities.parent) }
          end
          descartar(model, defi, existia)
          return { 'partes' => lista, 'arquivo' => arq, 'nome' => File.basename(arq, '.skp'), 'categoria' => categoria }
        end
        nome = File.basename(arq, '.skp')
        limpa = definicao_limpa(model, defi, nome)
        it = registrar(limpa, nome, categoria, origem_arquivo: limpa.equal?(defi) ? arq : nil)
        descartar(model, limpa, false) unless limpa.equal?(defi)
        descartar(model, defi, existia)
        { 'itens' => [it] }
      end

      # anexa só as partes escolhidas de um arquivo (cada uma vira uma ficha)
      def anexar_partes(arq, indices, categoria = nil)
        model = Sketchup.active_model
        defi, existia = carregar(model, arq)
        partes = partes_de(defi)
        novos = indices.map(&:to_i).uniq.map do |k|
          e = partes[k]
          next nil unless e
          d = e.respond_to?(:definition) ? e.definition : e.entities.parent
          registrar(d, nome_parte(e, k), categoria)
        end.compact
        descartar(model, defi, existia)
        { 'itens' => novos }
      end

      def anexar_pasta(dir, categoria = nil)
        novos = []
        erros = []
        Dir.glob(File.join(dir.to_s.tr('\\', '/'), '*.skp')).sort.first(60).each do |arq|
          begin
            r = anexar_arquivo(arq, categoria, escolher: false)
            novos.concat(r['itens'] || [])
          rescue StandardError => e
            erros << "#{File.basename(arq)}: #{e.message}"
          end
        end
        { 'itens' => novos, 'erros' => erros }
      end

      # componente ou grupo selecionado no modelo
      def anexar_selecao(categoria = nil)
        model = Sketchup.active_model
        e = model.selection.find { |s| s.is_a?(Sketchup::ComponentInstance) || s.is_a?(Sketchup::Group) }
        raise 'selecione no modelo o componente (ou grupo) da ferragem' unless e
        raise 'esse é um móvel da planê.mob; selecione só a ferragem' if Util.movel_de(e)
        d = e.respond_to?(:definition) ? e.definition : e.entities.parent
        nome = e.name.to_s.empty? ? d.name.to_s : e.name.to_s
        { 'itens' => [registrar(d, nome, categoria)] }
      end

      # grava o .skp da definição na biblioteca, com miniatura e ficha
      def registrar(defi, nome, categoria, origem_arquivo: nil, extra: nil)
        id = novo_id
        destino = File.join(pasta, id + '.skp')
        if origem_arquivo && File.exist?(origem_arquivo)
          File.binwrite(destino, File.binread(origem_arquivo))
        else
          ok = defi.save_as(destino)
          raise 'não foi possível gravar o componente' unless ok && File.exist?(destino)
        end
        begin
          defi.refresh_thumbnail if defi.respond_to?(:refresh_thumbnail)
          defi.save_thumbnail(File.join(pasta, id + '.png')) if defi.respond_to?(:save_thumbnail)
        rescue StandardError
          nil
        end
        cat = CATEGORIAS.include?(categoria.to_s) ? categoria.to_s : adivinhar_categoria(nome)
        it = {
          'id' => id, 'nome' => nome.to_s.strip.empty? ? 'ferragem' : nome.to_s.strip, 'marca' => '',
          'categoria' => cat, 'arquivo' => id + '.skp', 'medidas' => medidas(defi),
          'encaixe' => cat == 'puxador' || cat == 'dobradica' ? 'real' : 'esticar', 'virar' => false,
          'criado' => Time.now.strftime('%d/%m/%Y')
        }
        (extra || {}).each { |k, v| it[k] = v unless v.nil? }
        gravar(itens + [it])
        it
      end

      # ------------------------------------------------------------ regras das ferragens (tabela)
      # ferragens_regras.json do plugin + a cópia da Laís (na pasta de configurações), que manda por cima.
      # O motor (engine.js) recebe as regras prontas na abertura da janela e confere cada número.
      def arquivo_regras_usuario
        File.join(Util.pasta_usuario, 'ferragens_regras.json')
      end

      def regras_fabrica
        Util.ler_json(File.read(File.join(PASTA, 'ferragens_regras.json'), encoding: 'UTF-8'))
      rescue StandardError
        {}
      end

      def mesclar_regras(base, cima)
        return base unless cima.is_a?(Hash)
        out = base.dup
        cima.each { |k, v| out[k] = base[k].is_a?(Hash) && v.is_a?(Hash) ? mesclar_regras(base[k], v) : v }
        out
      end

      # devolve as regras; um erro de digitação na cópia dela não derruba nada: vale a de fábrica e
      # a mensagem fica em @erro_regras (mostrada uma vez por sessão)
      def regras
        base = regras_fabrica
        f = arquivo_regras_usuario
        return base unless File.exist?(f)
        minha = JSON.parse(File.read(f, encoding: 'UTF-8').sub(/\A\uFEFF/, ''))
        @erro_regras = nil
        mesclar_regras(base, minha)
      rescue StandardError => e
        @erro_regras = e.message.to_s[0, 160]
        base || {}
      end

      def erro_regras_novo
        return nil unless @erro_regras && @erro_regras != @erro_regras_avisado
        @erro_regras_avisado = @erro_regras
      end

      # Extensões › planê.mob › Marcenaria › Regras das ferragens: cria a cópia dela (se não houver) e abre
      def editar_regras
        f = arquivo_regras_usuario
        File.open(f, 'w:UTF-8') { |io| io.write(File.read(File.join(PASTA, 'ferragens_regras.json'), encoding: 'UTF-8')) } unless File.exist?(f)
        UI.messagebox("Vou abrir as regras das ferragens: dobradiças (quantas por altura de porta, a distância das pontas e o tipo) corrediças (os comprimentos que você compra e a folga no fundo) e o puxador de cada tipo de móvel novo.\n\n" \
                      "Troque só os números, salve e abra o móvel de novo na planê.mob para valer.\n" \
                      "Para voltar ao padrão, apague o arquivo:\n#{f}")
        UI.openURL('file:///' + f.tr('\\', '/'))
      rescue StandardError => e
        UI.messagebox("Não foi possível abrir as regras das ferragens: #{e.message}")
      end

      # ------------------------------------------------------------ biblioteca de fábrica
      # Ferragens que vêm com a planê.mob (lista em ferragens_fabrica.json). Os arquivos ficam no
      # repositório e são baixados uma vez só, na primeira vez que a pessoa abre as ferragens; depois
      # entram na biblioteca como os anexados (o plugin continua leve).
      def manifesto
        Util.ler_json(File.read(File.join(PASTA, 'ferragens_fabrica.json'), encoding: 'UTF-8'))
      rescue StandardError
        { 'versao' => 0, 'itens' => [] }
      end

      def marca_fabrica
        File.join(pasta, 'fabrica.ok')
      end

      def fabrica_pendente?
        v = manifesto['versao'].to_i
        v.positive? && (File.exist?(marca_fabrica) ? File.read(marca_fabrica).to_i : 0) < v
      end

      def pasta_downloads
        dir = File.join(pasta, 'fabrica')
        Dir.mkdir(dir) unless File.directory?(dir)
        dir
      end

      # baixa os arquivos que faltam, um por vez. bloco: |ok, erros|
      def baixar_fabrica(&fim)
        ja = itens.select { |i| i['origem'] == 'fabrica' }.map { |i| i['fabrica_arquivo'] }
        fila = (manifesto['itens'] || []).reject do |m|
          next true if ja.include?(m['arquivo'])
          c = File.join(pasta_downloads, m['arquivo'])
          File.exist?(c) && Digest::SHA256.file(c).hexdigest == m['sha256']
        end
        erros = []
        proximo = lambda do
          m = fila.shift
          next fim.call(erros.empty?, erros) unless m
          baixar_um(m) do |ok, erro|
            erros << "#{m['nome']}: #{erro}" unless ok
            proximo.call
          end
        end
        proximo.call
      end

      def baixar_um(m, ramos = Atualizar::RAMOS.dup, &bloco)
        ramo = ramos.shift
        return bloco.call(false, 'não encontrado') unless ramo
        Atualizar.baixar(Atualizar.url(ramo, "#{manifesto['pasta'] || 'ferragens'}/#{m['arquivo']}"), binario: true, sincrono_se_falhar: false) do |corpo, _erro|
          if corpo && Digest::SHA256.hexdigest(corpo) == m['sha256']
            File.binwrite(File.join(pasta_downloads, m['arquivo']), corpo)
            bloco.call(true, nil)
          else
            baixar_um(m, ramos, &bloco)
          end
        end
      end

      # importa os arquivos baixados para a biblioteca (uma vez por versão da lista)
      # primeira definição (em qualquer nível) cujo nome bate com o padrão
      def achar_definicao(defi, re, nivel = 0)
        return nil if nivel > 6
        defi.entities.each do |e|
          next unless e.is_a?(Sketchup::ComponentInstance) || e.is_a?(Sketchup::Group)
          d = def_de(e)
          return d if e.is_a?(Sketchup::ComponentInstance) && d.name.to_s.sub(/#\d+\z/, '') =~ re
          achado = achar_definicao(d, re, nivel + 1)
          return achado if achado
        end
        nil
      end

      def importar_fabrica(model)
        novos = []
        feitos = []
        lista = itens
        ja = lista.select { |i| i['origem'] == 'fabrica' }.map { |i| i['fabrica_arquivo'] }
        model.start_operation('planê.mob: biblioteca de fábrica', true)
        (manifesto['itens'] || []).each do |m|
          arq = File.join(pasta_downloads, m['arquivo'])
          next if ja.include?(m['arquivo']) || !File.exist?(arq)
          begin
            defi, existia = carregar(model, arq)
            extra = { 'origem' => 'fabrica', 'fabrica_arquivo' => m['arquivo'], 'marca' => m['marca'], 'codigo' => m['codigo'], 'encaixe' => m['encaixe'], 'tipo' => m['tipo'], 'folga' => m['folga'] }
            if m['partes'].is_a?(Array)
              # só as peças pedidas, procuradas pelo nome do componente (em qualquer nível do arquivo)
              m['partes'].each do |pt|
                d = achar_definicao(defi, Regexp.new(pt['regex'].to_s, Regexp::IGNORECASE))
                next unless d
                cat = pt['categoria'] || adivinhar_categoria(pt['nome'])
                novos << registrar(d, pt['nome'], cat, extra: extra.merge('encaixe' => pt['encaixe'] || (cat == 'corredica' ? 'esticar' : 'real'), 'tipo' => pt['tipo'], 'folga' => pt['folga']))
              end
            elsif m['dividir']
              partes_de(defi).select { |e| parte_util?(e) }.each_with_index do |e, k|
                nome = nome_parte(e, k, m['nome'])
                cat = m['categoria'] || adivinhar_categoria(nome)
                novos << registrar(def_de(e), nome, cat, extra: extra.merge('encaixe' => m['encaixe'] || (cat == 'corredica' ? 'esticar' : 'real')))
              end
            else
              limpa = definicao_limpa(model, defi, m['nome'])
              novos << registrar(limpa, m['nome'], m['categoria'], origem_arquivo: limpa.equal?(defi) ? arq : nil, extra: extra)
              descartar(model, limpa, false) unless limpa.equal?(defi)
            end
            descartar(model, defi, existia)
            feitos << m['arquivo']
            File.delete(arq) rescue nil # já está copiado na biblioteca
          rescue StandardError => e
            puts "planê.mob: ferragem de fábrica #{m['arquivo']}: #{e.message}"
          end
        end
        model.abort_operation # o que importa já está em disco: o modelo fica como estava
        todos = (manifesto['itens'] || []).all? { |m| ja.include?(m['arquivo']) || feitos.include?(m['arquivo']) }
        File.write(marca_fabrica, manifesto['versao'].to_s) if todos # se faltou algum, tenta de novo na próxima vez
        novos
      rescue StandardError => e
        model.abort_operation
        puts "planê.mob: biblioteca de fábrica: #{e.message}"
        []
      end

      def editar(dados)
        lista = itens
        it = lista.find { |i| i['id'] == dados['id'].to_s }
        return nil unless it
        %w[nome marca categoria encaixe notas].each { |k| it[k] = dados[k].to_s if dados.key?(k) }
        it['folga'] = dados['folga'].to_f if dados.key?('folga') && dados['folga'].to_f.positive?
        it['virar'] = dados['virar'] ? true : false if dados.key?('virar')
        it['categoria'] = 'outro' unless CATEGORIAS.include?(it['categoria'])
        gravar(lista)
        it
      end

      def remover(id)
        lista = itens
        it = lista.find { |i| i['id'] == id.to_s }
        return false unless it
        [caminho(it), File.join(pasta, it['id'].to_s + '.png')].each { |f| File.delete(f) if File.exist?(f) }
        gravar(lista - [it])
        @cache.delete(it['id'])
        true
      end

      # ------------------------------------------------------------ na geração
      def definicao(model, id)
        d = @cache[id]
        return d if d && d.valid? && d.model == model
        it = item(id)
        return nil unless it && File.exist?(caminho(it))
        d = model.definitions.load(caminho(it))
        # grupos de primeiro nível viram componentes: assim cada parte pode ir para um lugar (corrediça que abre)
        d.entities.grep(Sketchup::Group).each { |g| g.to_component if g.respond_to?(:to_component) } unless d.instances.length.positive?
        @cache[id] = d
        d
      rescue StandardError => e
        puts "planê.mob: não foi possível carregar a ferragem #{id}: #{e.message}"
        nil
      end

      # Transformação que leva o componente para dentro da caixa da peça (mm, origem na caixa)
      # b: { 'encaixe' => 'esticar'|'real', 'virar' => bool }
      def encaixe(bounds, caixa, b)
        mn = [bounds.min.x, bounds.min.y, bounds.min.z]
        d = [bounds.width, bounds.height, bounds.depth].map(&:to_f)
        t = caixa.map { |v| Util.mm(v).to_f }
        si = [0, 1, 2].sort_by { |k| [-d[k], k] }
        ti = [0, 1, 2].sort_by { |k| [-t[k], k] }
        # o motor diz em que eixo vai o comprimento (x, y ou z): vale mesmo quando esticar encolhe a peça
        eixo = %w[x y z].index(b['longo'].to_s)
        ti = [eixo] + ti.reject { |k| k == eixo } if eixo
        esc = [1.0, 1.0, 1.0]
        esc[0] = t[ti[0]] / d[si[0]] if b['encaixe'] == 'esticar' && d[si[0]] > 0
        sg = [1, 1, 1]
        # permutação ímpar espelharia o componente: gira 180° no eixo menor em vez disso
        sg[2] = -1 if paridade(si.zip(ti).sort_by(&:first).map(&:last)).odd?
        if b['virar']
          sg[1] = -sg[1]
          sg[2] = -sg[2]
        end
        m = Array.new(16, 0.0)
        o = [0.0, 0.0, 0.0]
        3.times do |k|
          s = esc[k] * sg[k]
          m[si[k] * 4 + ti[k]] = s # coluna si[k] (imagem do eixo de origem), linha ti[k]
          largura = esc[k] * d[si[k]]
          folga = (t[ti[k]] - largura) / 2.0
          folga = 0.0 if b['apoiar'] && %w[x y z].index(b['apoiar'].to_s) == ti[k] # apoiado (ex.: na base do vão)
          o[ti[k]] = sg[k] > 0 ? folga - esc[k] * mn[si[k]] : folga + esc[k] * (mn[si[k]] + d[si[k]])
        end
        m[12] = o[0]
        m[13] = o[1]
        m[14] = o[2]
        m[15] = 1.0
        Geom::Transformation.new(m)
      end

      def paridade(perm)
        p = perm.dup
        n = 0
        p.length.times do |i|
          while p[i] != i
            j = p[i]
            p[i], p[j] = p[j], p[i]
            n += 1
          end
        end
        n
      end

      # coloca a ferragem da biblioteca no lugar da peça; nil se não der (a peça é desenhada pelo motor).
      # Com "mover", as partes do arquivo vão cada uma para o seu lugar e a ferragem FUNCIONA:
      #  - corrediça: a parte junto da lateral fica no móvel, a do meio anda a metade e a de dentro sai com a gaveta;
      #  - dobradiça: a base (a parte mais funda) fica na lateral e o braço com o caneco gira com a porta.
      # ------------------------------------------------------------ dobradiça do fabricante
      # Acha o caneco no bloco: o círculo de raio ~17,5 mm (Ø35). Dá o centro do caneco, para que lado ele
      # aponta e para que lado vai o braço. Com isso o bloco é encaixado no furo da porta, qualquer que seja
      # a posição em que o fabricante desenhou. nil se não achar (fica o desenho da planê.mob).
      # Partes que se movem separadas: muitos arquivos vêm com tudo dentro de um grupo só (às vezes
      # vários grupos um dentro do outro). Desce até o nível em que há duas ou mais partes.
      # Lista de [entidade, transformação acumulada do invólucro até ela].
      def partes_niveladas(defi)
        tr = Geom::Transformation.new
        partes = partes_de(defi).select { |e| parte_util?(e) }
        guarda = 0
        while partes.length == 1 && guarda < 6 && def_de(partes[0]).entities.grep(Sketchup::Face).empty?
          dentro = partes_de(def_de(partes[0])).select { |e| parte_util?(e) }
          break if dentro.length < 1
          tr *= partes[0].transformation
          partes = dentro
          guarda += 1
        end
        partes.map { |e| [e, tr] }
      end

      def analisar_dobradica(defi)
        @analises ||= {}
        return @analises[defi] if @analises.key?(defi)
        achados = []
        # caminho: [[entidade, transformação do bloco até o pai dela], ...] do nível das partes até o arco
        andar = lambda do |ents, tr, caminho, nivel|
          ents.each do |e|
            if e.is_a?(Sketchup::Edge) && e.curve.is_a?(Sketchup::ArcCurve)
              c = e.curve
              # raio no tamanho real: os grupos de dentro podem estar em escala (ex.: 0,047)
              r = (c.xaxis.clone.tap { |v| v.length = c.radius }).transform(tr).length.to_mm
              volta = (c.end_angle - c.start_angle).abs
              if r.between?(15.5, 19.5)
                achados << { r: r, volta: volta, centro: c.center.transform(tr), normal: c.normal.transform(tr), caminho: caminho }
              end
            elsif (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && nivel < 8
              andar.call(def_de(e).entities, tr * e.transformation, caminho + [[e, tr]], nivel + 1)
            end
          end
        end
        partes_niveladas(defi).each { |e, t0| andar.call(def_de(e).entities, t0 * e.transformation, [[e, t0]], 1) }
        @analises[defi] = nil
        # o caneco costuma vir em arcos (quartos ou meias voltas): soma os arcos do mesmo centro e raio
        grupos = achados.group_by { |h| [h[:centro].to_a.map { |v| (v.to_mm / 0.5).round }, (h[:r] * 2).round] }
        canecos = grupos.values.map do |l|
          l.first.merge(volta: l.sum { |h| h[:volta] })
        end.select { |h| h[:volta] > 2.8 }
        return nil if canecos.empty?
        # o caneco: o círculo mais perto de 17,5 mm de raio
        a = canecos.min_by { |h| [(h[:r] - 17.5).abs, -h[:volta]] }
        centro = a[:centro]
        n = a[:normal].normalize
        massa = defi.bounds.center
        v = massa - centro
        # o caneco entra na porta; o resto (braço e base) fica do lado de dentro do móvel
        n = n.reverse if v.dot(n) < 0
        braco = v - Geom::Vector3d.new(n.x * v.dot(n), n.y * v.dot(n), n.z * v.dot(n))
        return nil if braco.length < 1.mm
        # a peça do caneco: o maior grupo em volta do arco que ainda tem o tamanho de um caneco com aba
        caneco = nil
        a[:caminho].reverse_each do |e, t|
          bb = Geom::BoundingBox.new
          db = def_de(e).bounds
          8.times { |i| bb.add(db.corner(i).transform(t * e.transformation)) }
          break if [bb.width, bb.height, bb.depth].max.to_mm > 75
          caneco = [e, t]
        end
        @analises[defi] = { centro: centro, normal: n, braco: braco.normalize, parte: a[:caminho].first[0],
                            caminho: a[:caminho].map(&:first), caneco: caneco,
                            # desenhada aberta (a 90°): o braço sai de lado do caneco, e não para trás dele
                            aberta: braco.length > v.dot(n).abs }
      rescue StandardError => e
        puts "planê.mob: análise da dobradiça: #{e.message}"
        nil
      end

      # transformação que leva o caneco do bloco para o furo da porta: centro → alvo, normal → +y (para
      # dentro do móvel), braço → para o lado da dobradiça (−x na porta que abre pela esquerda, +x pela direita)
      # eixo 'z': dobradiça no alto (basculante), o braço vai para cima em vez de para o lado
      def encaixe_dobradica(an, alvo, sinal, eixo = nil)
        n = an[:normal]
        a = an[:braco]
        s = Geom::Transformation.axes(an[:centro], a, n, a * n)
        at = eixo == 'z' ? Geom::Vector3d.new(0, 0, 1) : Geom::Vector3d.new(sinal.to_f, 0, 0)
        nt = Geom::Vector3d.new(0, 1, 0)
        d = Geom::Transformation.axes(alvo, at, nt, at * nt)
        d * s.inverse
      end

      # Dobradiça desenhada aberta a 90° (o comum nos arquivos dos fabricantes): a chapa e o braço, que na
      # peça real ficam presos na lateral, entram como na porta aberta: o plano da aba do caneco encostado
      # na face de dentro da lateral, o braço correndo para o fundo e o caneco à frente do móvel (à mesma
      # distância da borda da porta que o furo). Só o caneco anda com a porta.
      def encaixe_dobradica_fixa(an, b, sinal)
        al = b['alvo'] || {}
        lat = b['lateral'] || al['x']
        recuo = b['recuo'] || 39.5
        alvo = if b['eixo'] == 'z' # presa embaixo do tampo
                 Geom::Point3d.new(Util.mm(al['x']), Util.mm(al['y'].to_f - recuo.to_f), Util.mm(lat))
               else
                 Geom::Point3d.new(Util.mm(lat), Util.mm(al['y'].to_f - recuo.to_f), Util.mm(al['z']))
               end
        s = Geom::Transformation.axes(an[:centro], an[:braco], an[:normal], an[:braco] * an[:normal])
        at = Geom::Vector3d.new(0, 1, 0)
        nt = b['eixo'] == 'z' ? Geom::Vector3d.new(0, 0, -1) : Geom::Vector3d.new(-sinal.to_f, 0, 0) # para dentro do vão (o corpo da dobradiça fica fora da chapa)
        Geom::Transformation.axes(alvo, at, nt, at * nt) * s.inverse
      end

      # separa as peças do bloco: as que andam com a porta (caneco e o que está na aba dele) e as fixas.
      # [[entidade, transformação até o bloco, anda?], ...]; nil se não der para separar sem perder desenho
      def separar_caneco(defi, an)
        cn = an[:caneco]
        return nil unless cn
        cam = an[:caminho]
        out = []
        ok = true
        expandir = lambda do |e, t|
          return if !ok
          if e.equal?(cn[0])
            out << [e, t, true]
          elsif cam.include?(e)
            ents = def_de(e).entities
            unless ents.grep(Sketchup::Face).empty?
              ok = false
              return
            end
            filhos = ents.select { |x| x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance) }
            tf = t * e.transformation
            # aba do caneco: o que fica dentro da caixa da aba (parafusos) anda junto
            aba = nil
            if filhos.include?(cn[0])
              aba = Geom::BoundingBox.new
              db = def_de(cn[0]).bounds
              8.times { |i| aba.add(db.corner(i).transform(cn[0].transformation)) }
            end
            filhos.each do |x|
              if aba && !x.equal?(cn[0])
                bx = x.bounds
                fg = 3.mm
                if bx.min.x >= aba.min.x - fg && bx.max.x <= aba.max.x + fg && bx.min.y >= aba.min.y - fg &&
                   bx.max.y <= aba.max.y + fg && bx.min.z >= aba.min.z - fg && bx.max.z <= aba.max.z + fg
                  out << [x, tf, true]
                  next
                end
              end
              expandir.call(x, tf)
            end
          elsif parte_util?(e)
            out << [e, t, false]
          end
        end
        partes_niveladas(defi).each { |e, t0| expandir.call(e, t0) }
        return nil unless ok
        out.any? { |o| o[2] } && out.any? { |o| !o[2] } ? out : nil
      end

      def colocar_dobradica(model, defi, destino, p, raiz)
        b = p['biblio'] || {}
        an = analisar_dobradica(defi)
        return nil unless an
        al = b['alvo'] || {}
        sinal = b['sinal'].to_f.negative? ? -1 : 1
        tr = encaixe_dobradica(an, Geom::Point3d.new(Util.mm(al['x']), Util.mm(al['y']), Util.mm(al['z'])), sinal, b['eixo'])
        primeira = nil
        pecas = an[:aberta] ? separar_caneco(defi, an) : nil
        if pecas
          tf = encaixe_dobradica_fixa(an, b, sinal)
          # o corpo fixo (braço, articulações, chapa) fica todo atrás da porta fechada: na peça real as
          # articulações dobram atrás dela. Empurra para o fundo o que passaria do plano de trás da porta.
          plano = Util.mm(al['y'].to_f) + 0.5.mm
          frente = pecas.reject { |o| o[2] }.map do |e, t, _a|
            db = def_de(e).bounds
            (0..7).map { |i| db.corner(i).transform(tf * t * e.transformation).y }.min
          end.min
          tf = Geom::Transformation.translation([0, plano - frente, 0]) * tf if frente && frente < plano
          pecas.each do |e, t, anda|
            inst = if anda
                     destino.add_instance(def_de(e), tr * t * e.transformation)
                   else
                     (raiz || destino).add_instance(def_de(e), tf * t * e.transformation)
                   end
            inst.material = e.material if e.material
            inst.set_attribute(DICT, 'biblio', b['id'].to_s)
            primeira ||= inst
          end
          return primeira
        end
        partes = partes_niveladas(defi)
        if partes.length >= 2 && an[:parte] && partes.any? { |e, _t| e.equal?(an[:parte]) }
          # a parte do caneco vai com a porta; braço e base ficam presos na lateral
          partes.each do |e, t0|
            inst = (e.equal?(an[:parte]) ? destino : (raiz || destino)).add_instance(def_de(e), tr * t0 * e.transformation)
            inst.material = e.material if e.material
            inst.set_attribute(DICT, 'biblio', b['id'].to_s)
            primeira ||= inst
          end
        else
          # bloco inteiro (sem partes separadas): fica preso na lateral, como a base
          primeira = (raiz || destino).add_instance(defi, tr)
          primeira.set_attribute(DICT, 'biblio', b['id'].to_s)
        end
        primeira
      end

      def dobradica_ok?(model, id)
        defi = definicao(model, id.to_s)
        defi && analisar_dobradica(defi) ? true : false
      rescue StandardError
        false
      end

      # o bloco tem forma de perfil: o comprimento é pelo menos 4 vezes a segunda medida
      def perfil?(defi)
        d = medidas(defi)
        d[1].positive? && d[0] >= 4 * d[1]
      end

      def colocar(model, destino, p, grupos = {}, raiz = nil)
        b = p['biblio'] || {}
        defi = definicao(model, b['id'].to_s)
        return nil unless defi
        return colocar_dobradica(model, defi, destino, p, raiz) if b['modo'] == 'dobradica'
        # esticar só serve para perfil (trilho, corrediça, puxador perfil). Um arquivo que não é comprido
        # (kit com chapa de exemplo, par de corrediças com a gaveta...) viraria um bloco enorme fora do
        # lugar: fica o desenho da planê.mob, que encaixa na medida.
        return nil if b['encaixe'] == 'esticar' && !perfil?(defi)
        caixa = [p['dx'].to_f, p['dy'].to_f, p['dz'].to_f]
        tr = Geom::Transformation.translation([Util.mm(p['x']), Util.mm(p['y']), Util.mm(p['z'])]) * encaixe(defi.bounds, caixa, b)
        mv = b['mover']
        if mv.is_a?(Hash) && raiz
          inst = colocar_partes(defi, tr, mv.merge('id' => b['id']), destino, grupos || {}, raiz)
          return inst if inst
        end
        inst = destino.add_instance(defi, tr)
        inst.set_attribute(DICT, 'biblio', b['id'].to_s)
        inst
      rescue StandardError => e
        puts "planê.mob: ferragem da biblioteca não encaixou (#{p['nome']}): #{e.message}"
        nil
      end

      def colocar_partes(defi, tr, mv, destino, grupos, raiz)
        partes = partes_de(defi).select { |e| parte_util?(e) }
        return nil if partes.length < 2 || defi.entities.grep(Sketchup::Face).any?
        eixo = %w[x y z].index(mv['eixo'].to_s) || 0
        ordem = partes.map do |e|
          c = e.bounds.center.transform(tr)
          [e, [c.x, c.y, c.z][eixo]]
        end.sort_by { |_e, v| v }
        ordem.reverse! if mv['parede'] == 'max'
        n = ordem.length
        primeira = nil
        ordem.each_with_index do |(e, _v), k|
          alvo = if mv['tipo'] == 'dobradica'
                   k.zero? ? raiz : destino
                 elsif k.zero?
                   raiz
                 elsif k == n - 1
                   ents_de(grupos[mv['movel'].to_s]) || destino
                 else
                   ents_de(grupos[mv['meio'].to_s]) || ents_de(grupos[mv['movel'].to_s]) || destino
                 end
          inst = alvo.add_instance(def_de(e), tr * e.transformation)
          inst.material = e.material if e.material
          inst.set_attribute(DICT, 'biblio', mv['id'].to_s)
          primeira ||= inst
        end
        primeira
      end

      def ents_de(g)
        g && g.valid? ? g.entities : nil
      end
    end

    # Minhas texturas: imagens (jpg/png) anexadas pela usuária, organizadas em pastas. Ficam copiadas em
    # marce/texturas, com a ficha em texturas.json; a janela mostra cada pasta como um botãozinho de filtro.
    module Texturas
      EXTENSOES = %w[.jpg .jpeg .png .bmp .tif .tiff .webp].freeze

      module_function

      def pasta
        dir = File.join(Util.pasta_usuario, 'texturas')
        Dir.mkdir(dir) unless File.directory?(dir)
        dir
      end

      def arquivo_fichas
        File.join(pasta, 'texturas.json')
      end

      def itens
        return [] unless File.exist?(arquivo_fichas)
        l = Util.ler_json(File.read(arquivo_fichas, encoding: 'UTF-8'))
        l.is_a?(Array) ? l : []
      rescue StandardError
        []
      end

      def gravar(lista)
        tmp = arquivo_fichas + '.tmp'
        File.open(tmp, 'wb') { |f| f.write(Util.json(lista)) }
        File.rename(tmp, arquivo_fichas)
      end

      def caminho(id)
        it = itens.find { |i| i['id'] == id.to_s }
        return nil unless it
        c = File.join(pasta, it['arquivo'].to_s)
        File.exist?(c) ? c : nil
      end

      # endereço file:/// da imagem para a miniatura na janela
      def url(caminho)
        partes = caminho.to_s.tr('\\', '/').sub(%r{\A/+}, '').split('/')
        seguras = partes.each_with_index.map do |p, i|
          next p if i.zero? && p =~ /\A[A-Za-z]:\z/
          p.bytes.map { |b| (b.chr =~ /[A-Za-z0-9._~\-]/) ? b.chr : format('%%%02X', b) }.join
        end
        'file:///' + seguras.join('/')
      end

      def para_janela
        itens.map do |i|
          c = File.join(pasta, i['arquivo'].to_s)
          i.merge('img' => File.exist?(c) ? url(c) : nil, 'existe' => File.exist?(c))
        end
      end

      def nome_de(arq)
        File.basename(arq, '.*').tr('_-', '  ').squeeze(' ').strip
      end

      def anexar(arquivos, nome_pasta)
        lista = itens
        novos = []
        arquivos.each do |arq|
          next unless EXTENSOES.include?(File.extname(arq).downcase) && File.file?(arq)
          id = "t#{Time.now.strftime('%y%m%d%H%M%S')}#{rand(10_000).to_s.rjust(4, '0')}"
          destino = id + File.extname(arq).downcase
          File.binwrite(File.join(pasta, destino), File.binread(arq))
          it = { 'id' => id, 'nome' => nome_de(arq), 'pasta' => nome_pasta.to_s.strip.empty? ? 'minhas texturas' : nome_pasta.to_s.strip,
                 'arquivo' => destino, 'largura' => 1200, 'cor' => nil }
          lista << it
          novos << it
        end
        gravar(lista)
        novos
      end

      def anexar_arquivo
        arq = UI.openpanel('Escolha a imagem da textura (jpg ou png)', '', 'Imagens|*.jpg;*.jpeg;*.png;*.bmp;*.tif;*.webp||')
        arq ? anexar([arq], 'minhas texturas') : nil
      end

      # uma pasta inteira vira uma pasta da biblioteca (com o mesmo nome)
      def anexar_pasta
        dir = UI.select_directory(title: 'Pasta com as imagens das texturas')
        return nil unless dir
        arqs = Dir.glob(File.join(dir.to_s.tr('\\', '/'), '*')).select { |a| EXTENSOES.include?(File.extname(a).downcase) }.sort.first(200)
        anexar(arqs, File.basename(dir.to_s))
      end

      def editar(dados)
        lista = itens
        it = lista.find { |i| i['id'] == dados['id'].to_s }
        return nil unless it
        %w[nome pasta cor].each { |k| it[k] = dados[k].to_s if dados.key?(k) && !dados[k].to_s.empty? }
        it['largura'] = dados['largura'].to_f if dados['largura'].to_f > 50
        gravar(lista)
        it
      end

      def remover(id)
        lista = itens
        it = lista.find { |i| i['id'] == id.to_s }
        return false unless it
        c = File.join(pasta, it['arquivo'].to_s)
        File.delete(c) if File.exist?(c)
        gravar(lista - [it])
        true
      end
    end
  end
end
