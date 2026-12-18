# planê.mob — autoteste dentro do SketchUp
#
# Extensões → planê.mob → Autoteste. A janela (ui/autoteste.html) calcula vários móveis com o
# motor e manda um por vez; aqui cada um é gerado de verdade no modelo, conferido (peças,
# portas e gavetas, faces, medidas, materiais, etiquetas, abrir/fechar, edição) e tudo é
# desfeito no fim (abort_operation): o modelo da usuária volta exatamente como estava.
# Vistas e cortes do detalhamento: só num arquivo vazio (Arquivo › Novo), com um armário de teste.
module ArqLais
  module Marce
    module Autoteste
      module_function

      def abrir
        if @dlg && @dlg.visible?
          @dlg.bring_to_front
          return
        end
        d = UI::HtmlDialog.new(
          dialog_title: 'planê.mob · autoteste',
          preferences_key: 'ArqLais_Marce_Autoteste',
          scrollable: true, resizable: true,
          width: 820, height: 820, min_width: 620, min_height: 520,
          style: UI::HtmlDialog::STYLE_DIALOG
        )
        d.set_file(File.join(PASTA_UI, 'autoteste.html'))
        d.add_action_callback('pronto') { |_c, _j| d.execute_script("Auto.iniciar(#{Util.json(ambiente)})") }
        d.add_action_callback('caso') do |_c, j|
          r = rodar_caso(Util.ler_json(j) || {})
          d.execute_script("Auto.resultado(#{Util.json(r)})")
        end
        d.add_action_callback('relatorio') do |_c, j|
          r = testar_relatorio(Util.ler_json(j) || {})
          d.execute_script("Auto.resultado(#{Util.json(r)})")
        end
        d.add_action_callback('detalhamento') do |_c, _j|
          r = testar_detalhamento
          d.execute_script("Auto.resultado(#{Util.json(r)})")
        end
        d.add_action_callback('salvar') do |_c, j|
          caminho = salvar_texto((Util.ler_json(j) || {})['texto'].to_s)
          d.execute_script("Auto.salvo(#{Util.json(caminho.to_s)})")
        end
        d.add_action_callback('fechar') { |_c, _j| d.close }
        d.set_on_closed { @dlg = nil if @dlg.equal?(d) }
        @dlg = d
        d.show
      end

      # ------------------------------------------------------------ ambiente
      def ambiente
        itens = []
        ok = ->(nome, cond, det = nil) { itens << { 'nome' => nome, 'ok' => cond ? true : false, 'detalhe' => det.to_s } }
        ok.call("SketchUp #{Sketchup.version}", Sketchup.version.to_i >= 17, 'Ruby ' + RUBY_VERSION)
        faltam = %w[index.html app.js engine.js render.js report.js detalhes.js nesting.js catalogo.js ajuda.js ilustra.js style.css autoteste.html].reject { |f| File.exist?(File.join(PASTA_UI, f)) }
        ok.call('arquivos da janela', faltam.empty?, faltam.empty? ? 'todos presentes' : 'faltam: ' + faltam.join(', '))
        tex = %w[veio_v.png veio_h.png veio_carvalho_v.jpg veio_catedral_v.jpg veio_nogueira_v.jpg veio_linear_v.jpg].reject { |f| File.exist?(File.join(PASTA, 'texturas', f)) }
        ok.call('texturas de veio', tex.empty?, tex.empty? ? 'ok' : 'faltam: ' + tex.join(', '))
        begin
          teste = File.join(Util.pasta_usuario, 'autoteste.tmp')
          File.write(teste, 'ok')
          File.delete(teste)
          ok.call('pasta de configurações gravável', true, Util.pasta_usuario)
        rescue StandardError => e
          ok.call('pasta de configurações gravável', false, e.message)
        end
        begin
          arq = File.join(Sketchup.temp_dir, "marce_autoteste_#{Time.now.to_i}.png")
          gravou = Sketchup.active_model.active_view.write_image(filename: arq, width: 64, height: 48, antialias: false, transparent: false)
          ok.call('captura de imagem da vista', gravou && File.exist?(arq), gravou ? 'ok' : 'write_image não gravou')
          File.delete(arq) if File.exist?(arq)
        rescue StandardError => e
          ok.call('captura de imagem da vista', false, e.message)
        end
        ok.call('download para atualização', defined?(Sketchup::Http::Request) ? true : false, defined?(Sketchup::Http::Request) ? 'Sketchup::Http disponível' : 'sem Sketchup::Http (usa Net::HTTP)')
        fab = Biblioteca.itens.count { |i| i['origem'] == 'fabrica' }
        ok.call('ferragens da planê.mob na biblioteca', !Biblioteca.fabrica_pendente?, Biblioteca.fabrica_pendente? ? 'ainda não baixadas: abra a etapa Ferragens com internet' : "#{fab} ferragens")
        regras = Biblioteca.regras
        erro_r = Biblioteca.instance_variable_get(:@erro_regras)
        dob = regras['dobradicas'].is_a?(Hash) ? regras['dobradicas'] : {}
        ok.call('regras das ferragens (tabela)', erro_r.nil? && dob['quantidadePorAltura'].is_a?(Array),
                erro_r ? "sua cópia tem erro de digitação: #{erro_r}" : (File.exist?(Biblioteca.arquivo_regras_usuario) ? 'usando a sua cópia' : 'regras de fábrica'))
        ok.call(*teste_nome_feltro)
        begin
          n_acv = defined?(Kit::Acervo) ? Kit::Acervo.itens.size : nil
          ok.call('acervo de decoração', !n_acv.nil? && File.directory?(Kit::Acervo.pasta), n_acv.nil? ? 'decoração não carregou' : "#{n_acv} objeto(s) guardado(s)")
        rescue StandardError => e
          ok.call('acervo de decoração', false, e.message)
        end
        ok.call("versão da planê.mob #{VERSAO}", true, PASTA)
        { 'versao' => VERSAO, 'itens' => itens, 'regras' => regras }
      end

      # nome em letras de feltro: monta "Ana" num grupo dentro de uma operação desfeita no fim
      # (o arquivo aberto não muda)
      def teste_nome_feltro
        rot = 'nome em letras de feltro (fonte 3D)'
        model = Sketchup.active_model
        return [rot, false, 'decoração não carregou'] unless defined?(Kit::Nome)
        letras = 0
        model.start_operation('planê.mob: autoteste do nome', true)
        begin
          g = model.entities.add_group
          letras = Kit::Nome.montar(g, 'texto' => 'Ana', 'alt' => 10, 'esp' => 1, 'cores' => 'alternar')[:pecas]
        ensure
          model.abort_operation
        end
        [rot, letras == 3, letras == 3 ? '3 letras de 3' : "saíram #{letras} letras de 3"]
      rescue StandardError => e
        [rot, false, "#{e.class}: #{e.message}"]
      end

      # ------------------------------------------------------------ um móvel
      def rodar_caso(dados)
        nome = dados['nome'].to_s
        res = []
        ok = ->(n, cond, det = nil) { res << { 'nome' => n, 'ok' => cond ? true : false, 'detalhe' => det.to_s } }
        model = Sketchup.active_model
        pecas = dados.dig('modelo', 'pecas') || []
        conjs = dados.dig('modelo', 'conjuntos') || []
        spec = dados['spec'] || {}
        t0 = Time.now
        model.start_operation('planê.mob: autoteste', true)
        begin
          grupo, erros = Construtor.gerar(model, dados, {}, operacao: false)
          ok.call('gera o móvel no modelo', grupo && grupo.valid?, "#{pecas.length} peças em #{((Time.now - t0) * 1000).round} ms")
          ok.call('nenhuma peça falhou ao desenhar', erros.to_i.zero?, erros.to_i.zero? ? 'ok' : "#{erros} peça(s) com erro (veja o Console Ruby)")

          inst = []
          movs = []
          andar = lambda do |ents|
            ents.each do |e|
              if e.is_a?(Sketchup::ComponentInstance) then inst << e
              elsif e.is_a?(Sketchup::Group)
                movs << e if AbrirFechar.movel?(e)
                andar.call(e.entities)
              end
            end
          end
          andar.call(Util.entidades_de(grupo))
          ok.call('cada peça virou um componente', inst.length == pecas.length, "#{inst.length} de #{pecas.length}")
          ok.call('portas, gavetas e aramados como grupos móveis', movs.length == conjs.length, "#{movs.length} de #{conjs.length}")

          sem_face = inst.select { |i| i.definition.entities.grep(Sketchup::Face).length < 3 }.map { |i| i.definition.name }.uniq
          ok.call('todas as peças têm faces', sem_face.empty?, sem_face.empty? ? 'ok' : sem_face.first(4).join(', '))
          if inst.first.respond_to?(:manifold?)
            nao_solidas = inst.reject(&:manifold?).map { |i| i.definition.name }.uniq
            ok.call('peças sólidas (fechadas)', nao_solidas.empty?, nao_solidas.empty? ? 'ok' : nao_solidas.first(4).join(', '))
          end
          sem_mat = inst.count { |i| i.material.nil? && i.definition.entities.grep(Sketchup::Face).all? { |f| f.material.nil? } }
          ok.call('todas as peças com material', sem_mat.zero?, sem_mat.zero? ? 'ok' : "#{sem_mat} sem material")
          sem_tag = inst.count { |i| i.layer.nil? || i.layer == model.layers[0] }
          ok.call('todas as peças com etiqueta (tag)', sem_tag.zero?, sem_tag.zero? ? 'ok' : "#{sem_tag} na Untagged")

          bb = Geom::BoundingBox.new
          inst.each { |i| bb.add(i.bounds) } # coordenadas locais do grupo do móvel
          l = bb.width.to_mm
          pf = bb.height.to_mm
          a = bb.depth.to_mm
          lim = ->(v, alvo, mais) { v >= alvo.to_f - 2 && v <= alvo.to_f + mais }
          med = format('%.0f × %.0f × %.0f mm (pedido %d × %d × %d)', l, pf, a, spec['L'].to_i, spec['D'].to_i, spec['H'].to_i)
          ok.call('medidas do móvel conferem', lim.call(l, spec['L'], 160) && lim.call(pf, spec['D'], 220) && lim.call(a, spec['H'], 80), med)

          AbrirFechar.todos(grupo, true, operacao: false)
          abertos = movs.count { |g| AbrirFechar.aberto?(g) }
          ok.call('abrir tudo abre todas as portas e gavetas', abertos == movs.length, "#{abertos} de #{movs.length}")
          AbrirFechar.todos(grupo, false, operacao: false)
          fechados = movs.count { |g| !AbrirFechar.aberto?(g) }
          ok.call('fechar tudo volta cada peça ao lugar exato', fechados == movs.length, "#{fechados} de #{movs.length}")

          n_defs = model.definitions.length
          2.times { Construtor.gerar(model, dados, { grupo: grupo }, operacao: false) }
          ok.call('editar 2× não acumula componentes velhos', model.definitions.length == n_defs, "#{n_defs} → #{model.definitions.length}")
          spec_salvo = Util.ler_json(grupo.get_attribute(DICT, 'spec') || '{}') || {}
          ok.call('dados do móvel gravados para editar depois', spec_salvo['L'].to_i == spec['L'].to_i, spec_salvo.empty? ? 'sem atributo spec' : 'ok')

          if dados['captura'] && model.entities.include?(grupo)
            imgs = Exportar.capturar_imagens(model, grupo, operacao: false)
            faltam = %w[iso aberto topo].reject { |k| imgs[k].is_a?(String) && imgs[k].start_with?('data:image/') }
            ok.call('fotos do móvel para o relatório (fechado, aberto, interior)', faltam.empty?, faltam.empty? ? 'ok' : 'faltou: ' + faltam.join(', '))
          end
        rescue StandardError => e
          ok.call('erro durante o teste', false, "#{e.class}: #{e.message} · #{(e.backtrace || []).first(2).join(' · ')}")
        ensure
          model.abort_operation
        end
        { 'nome' => nome, 'itens' => res }
      end

      # ------------------------------------------------------------ relatório
      def testar_relatorio(dados)
        res = []
        ok = ->(n, cond, det = nil) { res << { 'nome' => n, 'ok' => cond ? true : false, 'detalhe' => det.to_s } }
        html = dados['html'].to_s
        begin
          final = Exportar.embutir_scripts(html.sub('/*MARCE_FONTES*/') { Exportar.css_fontes })
          ok.call('scripts embutidos no relatório', final !~ /<script data-marce=/ && final.include?('MarceRelatorio'), "#{(final.bytesize / 1024.0).round} KB")
          ok.call('fontes embutidas no relatório', final.include?('font/woff2;base64') || final.include?('woff2;base64'), 'Poppins e The Seasons')
          caminho = File.join(Sketchup.temp_dir, 'marce_autoteste_relatorio.html')
          File.open(caminho, 'wb') { |f| f.write(final) }
          ok.call('relatório gravado em disco', File.size?(caminho).to_i > 50_000, caminho)
          File.delete(caminho) if File.exist?(caminho)
          csv = dados['csv'].to_s
          caminho2 = File.join(Sketchup.temp_dir, 'marce_autoteste_lista.csv')
          File.open(caminho2, 'wb') { |f| f.write(csv) }
          ok.call('lista de peças (CSV) gravada', File.size?(caminho2).to_i > 200 && csv.start_with?('Nº;Peça'), "#{csv.lines.length} linhas")
          File.delete(caminho2) if File.exist?(caminho2)
        rescue StandardError => e
          ok.call('erro no relatório', false, "#{e.class}: #{e.message}")
        end
        { 'nome' => 'relatório e lista de peças', 'itens' => res }
      end

      # ------------------------------------------------------------ detalhamento (vistas e cortes)
      # Só roda em arquivo vazio (nunca no projeto aberto): monta um armário de teste de 2 módulos com
      # portas, cria as cenas como no M01 e confere pela imagem se cada corte mostra o lado de dentro.
      # Tudo dentro de uma operação desfeita no fim; câmera e estilo voltam como estavam.
      COR_FRENTE = [235, 40, 235].freeze  # portas do armário de teste
      # lateral esquerda do armário de teste: amarelo, porque o céu azul do estilo padrão parecia o ciano
      # de antes e deixava o corte lateral "inconclusivo"
      COR_LATERAL = [240, 200, 20].freeze
      # durante as fotos do teste: sem céu e sem chão, fundo branco (nada no fundo parece a cor da peça)
      FUNDO_TESTE = { 'DrawHorizon' => false, 'DrawGround' => false }.freeze
      NOME_DET = 'detalhamento (vistas e cortes)'.freeze

      def testar_detalhamento
        res = []
        ok = ->(n, cond, det = nil) { res << { 'nome' => n, 'ok' => cond ? true : false, 'detalhe' => det.to_s } }
        model = Sketchup.active_model
        unless model.entities.size.zero? && model.pages.size.zero?
          ok.call('rodar num arquivo novo', false, 'este teste só roda em arquivo vazio, para não mexer no seu projeto: Arquivo › Novo e rode o autoteste de novo')
          return { 'nome' => NOME_DET, 'itens' => res }
        end
        view = model.active_view
        cam_antes = copiar_camera(view.camera)
        ro = model.rendering_options
        estilo = {}
        %w[RenderMode ModelTransparency DisplayColorByLayer DisplaySectionPlanes DisplaySectionCuts DrawHorizon DrawGround BackgroundColor].each { |k| estilo[k] = ro[k] }
        pasta = File.join(Sketchup.temp_dir, "planemob-autoteste-#{Time.now.to_i}")
        Dir.mkdir(pasta) unless File.directory?(pasta)
        model.start_operation('planê.mob: autoteste do detalhamento', true)
        begin
          mov = armario_teste(model)
          pl = Detalhar.plano_movel(model, {})
          ok.call('lê o armário de teste (reto, 2 módulos)', pl && pl['bracos'].size == 1, pl ? "#{pl['bracos'].size} braço(s)" : 'não achou as peças')
          lat = pl ? pl['cortes'].select { |c| c['tipo'] == 'lateral' }.map { |c| c['pos'].to_f.round } : []
          ok.call('um corte lateral no meio de cada módulo', lat.size == 2 && (lat[0] - 300).abs <= 5 && (lat[1] - 900).abs <= 5, "#{lat.join(' e ')} mm (esperado 300 e 900)")

          arq = File.join(pasta, 'M01 - Armario teste.skp')
          mov.definition.save_as(arq)
          ok.call('grava o arquivo do móvel (salvar como do componente)', File.size?(arq).to_i > 0, File.size?(arq) ? "#{(File.size(arq) / 1024.0).round} KB" : 'não gravou')

          r = Detalhar.criar_cenas(model, ajuste: {}, operacao: false)
          lista = pl ? DetalharPlano.cenas(pl) : []
          ok.call('cria as cenas do móvel', r['ok'] && model.pages.size == lista.size && lista.size.positive?, r['msg'])
          ok.call('todas as cenas em vista paralela', model.pages.size.positive? && model.pages.all? { |pg| !pg.camera.perspective? }, "#{model.pages.size} cenas")
          cot = Detalhar.cotas_feitas(model)
          no_corte = ->(d) { d.layer.get_attribute(Detalhar::DICT_D, 'cotas').to_s.start_with?('corte_') }
          med = ->(t, corte = false) { cot.select { |d| d.get_attribute(Detalhar::DICT_D, 'cota') == t && no_corte.call(d) == corte }.map { |d| d.length.to_mm.round }.sort }
          ok.call('cotas no móvel (largura, módulos, altura e profundidade)', med.call('largura') == [1218] && med.call('modulo') == [600, 600] && med.call('altura') == [800, 800, 800] && med.call('profundidade') == [518, 518],
                  "largura #{med.call('largura').join(', ')} · módulos #{med.call('modulo').join(', ')} · altura #{med.call('altura').join(', ')} · profundidade #{med.call('profundidade').join(', ')} mm (esperado 1218 · 600, 600 · 800 nas 3 vistas · 518, com as laterais e as portas)")
          ok.call('cotas internas nos cortes (vão livre)', med.call('vao_modulo', true) == [582, 582] && med.call('vao', true).uniq == [764],
                  "vão dos módulos #{med.call('vao_modulo', true).join(', ')} · vão entre base e tampo #{med.call('vao', true).uniq.join(', ')} mm (esperado 582, 582 · 764)")
          ok.call('LayOut disponível para montar as pranchas', PranchasLayout.disponivel?, PranchasLayout.disponivel? ? 'ok' : 'a API do LayOut não carregou neste SketchUp: mande este resultado')
          frente = model.pages.find { |pg| pg.name.include?('Vista frontal') }
          tags = Detalhar.tags_cotas(model)
          so_dela = frente && !tags.empty? && tags.all? { |l| (frente.layers.include?(l)) == (l.get_attribute(Detalhar::DICT_D, 'cotas') != 'frontal') }
          ok.call('cada cena mostra só as cotas dela', so_dela, "#{tags.size} etiquetas de cotas")

          ro['RenderMode'] = 2
          ro['ModelTransparency'] = false
          ro['DisplayColorByLayer'] = false
          ro['DisplaySectionPlanes'] = false
          ro['DisplaySectionCuts'] = true
          FUNDO_TESTE.each { |k, v| ro[k] = v }
          ro['BackgroundColor'] = Sketchup::Color.new(255, 255, 255)
          medidas = []
          [['frontal', COR_FRENTE, 'as portas'], ['lateral', COR_LATERAL, 'a lateral esquerda']].each do |tipo, cor, some|
            i = lista.index { |c| c["corte"] && c["nome"].sub(/\A\d+ /, "").start_with?("Corte #{tipo}") }
            sp = i && Detalhar.cortes(model).find { |s| s.respond_to?(:name) && s.name == lista[i]['corte']['nome'] }
            unless sp && model.pages[i]
              ok.call("corte #{tipo} mostra o lado de dentro", false, 'não achei o corte nas cenas')
              next
            end
            model.entities.active_section_plane = sp
            view.camera = model.pages[i].camera
            certo = fracao_cor(view, File.join(pasta, "#{tipo}-1.png"), cor)
            a, b, c, d = sp.get_plane
            sp.set_plane([-a, -b, -c, -d])
            outro = fracao_cor(view, File.join(pasta, "#{tipo}-2.png"), cor)
            sp.set_plane([a, b, c, d])
            medidas << [tipo, some, certo, outro]
          end
          medidas.each do |tipo, some, certo, outro|
            if certo.nil? || outro.nil?
              ok.call("corte #{tipo} mostra o lado de dentro", false, 'não deu para ler a imagem da vista neste SketchUp (mande este resultado)')
            elsif certo < 0.01 && outro > 0.04
              ok.call("corte #{tipo} mostra o lado de dentro", true, "#{some}: #{pct(certo)} da imagem no corte (do outro lado, #{pct(outro)})")
            elsif outro < 0.01 && certo > 0.04
              dica = Detalhar.sentido.negative? ? 'você tinha usado inverter cortes antes: use de novo uma vez' : 'use inverter cortes uma vez: os próximos arquivos já saem certos'
              ok.call("corte #{tipo} mostra o lado de dentro", false, "está mostrando o lado de fora (#{some}: #{pct(certo)} da imagem): #{dica}")
            else
              ok.call("corte #{tipo} mostra o lado de dentro", false, "imagem inconclusiva (#{pct(certo)} e #{pct(outro)}): mande este resultado")
            end
          end
          # só as medidas claras contam: imagem inconclusiva não diz nada sobre o lado padrão
          claras = medidas.select { |_t, _s, certo, outro| certo && outro && ((certo < 0.01 && outro > 0.04) || (outro < 0.01 && certo > 0.04)) }
          padrao = claras.map { |_t, _s, certo, _o| (certo < 0.01) == Detalhar.sentido.positive? }
          unless padrao.empty?
            ok.call('lado padrão dos cortes da planê.mob', padrao.all?, padrao.all? ? 'o padrão (olhar da câmera) está certo neste SketchUp' : 'o padrão está ao contrário neste SketchUp: mande este resultado')
          end
        rescue StandardError => e
          ok.call('erro durante o teste', false, "#{e.class}: #{e.message} · #{(e.backtrace || []).first(2).join(' · ')}")
        ensure
          model.abort_operation
          restaurar_detalhamento(model, view, cam_antes, estilo, res, ok)
          limpar_pasta(pasta)
        end
        { 'nome' => NOME_DET, 'itens' => res }
      end

      def armario_teste(model)
        mats = model.materials
        frente = mats.add('planê.mob autoteste frente')
        frente.color = Sketchup::Color.new(*COR_FRENTE)
        lateral = mats.add('planê.mob autoteste lateral')
        lateral.color = Sketchup::Color.new(*COR_LATERAL)
        mov = model.entities.add_group
        mov.name = 'Armário de teste'
        ents = mov.entities
        # cm: 120 de largura, 2 módulos de 60, 50 de fundo, 80 de altura; frente em y = 0
        (0..2).each { |i| peca(ents, i * 60 - 0.9, 0, 0, 1.8, 50, 80, i.zero? ? lateral : nil) }
        peca(ents, 0, 0, 0, 120, 50, 1.8)
        peca(ents, 0, 0, 78.2, 120, 50, 1.8)
        peca(ents, 0, 49.4, 0, 120, 0.6, 80)
        peca(ents, 0, -1.8, 0, 59.8, 1.8, 80, frente)
        peca(ents, 60.2, -1.8, 0, 59.8, 1.8, 80, frente)
        mov
      end

      def peca(ents, x, y, z, l, p, a, mat = nil)
        g = ents.add_group
        f = g.entities.add_face([0, 0, 0], [l.cm, 0, 0], [l.cm, p.cm, 0], [0, p.cm, 0])
        f.reverse! if f.normal.z < 0
        f.pushpull(a.cm)
        g.transformation = Geom::Transformation.translation([x.cm, y.cm, z.cm])
        g.material = mat if mat
        g
      end

      def fracao_cor(view, arq, alvo)
        return nil unless defined?(Sketchup::ImageRep)
        larg = 240
        alt = view.vpwidth.to_i.positive? ? (larg * view.vpheight.to_f / view.vpwidth).round.clamp(120, 360) : 180
        return nil unless view.write_image(filename: arq, width: larg, height: alt, antialias: false, transparent: false)
        return nil unless File.size?(arq)
        cores = Sketchup::ImageRep.new(arq).colors
        return nil if cores.nil? || cores.empty?
        cores.count { |c| parecida?(c, alvo) }.to_f / cores.size
      rescue StandardError
        nil
      end

      # parecida no tom (a luz escurece a face, mas não muda o tom): os dois canais fortes da cor alvo
      # bem acima do fraco
      def parecida?(c, alvo)
        v = [c.red, c.green, c.blue]
        fraco = alvo.index(alvo.min)
        fortes = [0, 1, 2] - [fraco]
        fortes.all? { |k| v[k] > 50 } && v[fraco] < 0.55 * fortes.map { |k| v[k] }.min
      end

      def pct(f) "#{(f * 100).round(1)}%" end

      def copiar_camera(c)
        n = Sketchup::Camera.new(c.eye, c.target, c.up)
        n.perspective = c.perspective?
        c.perspective? ? (n.fov = c.fov) : (n.height = c.height)
        n
      rescue StandardError
        nil
      end

      # o teste começou num arquivo vazio: o que sobrar depois de desfazer é do teste
      def restaurar_detalhamento(model, view, cam, estilo, res, ok)
        estilo.each { |k, v| model.rendering_options[k] = v unless v.nil? }
        view.camera = cam if cam
        sobra = model.entities.size + model.pages.size
        if sobra.positive?
          model.start_operation('planê.mob: limpar autoteste', true)
          model.entities.active_section_plane = nil
          model.pages.to_a.each { |pg| model.pages.erase(pg) }
          model.entities.clear!
          model.commit_operation
        end
        model.delete_attribute(Detalhar::DICT_D) if model.get_attribute(Detalhar::DICT_D, 'plano')
        %w[frente lateral].each do |k|
          m = model.materials["planê.mob autoteste #{k}"]
          model.materials.remove(m) if m && model.materials.respond_to?(:remove)
        end
        # etiquetas das cotas do armário de teste (o desfazer já tira; isto é só se sobrar)
        Detalhar.tags_cotas(model).each { |l| model.layers.remove(l) if model.layers.respond_to?(:remove) }
        ok.call('o arquivo voltou como estava (sem cenas, cortes nem peças do teste)', model.entities.size.zero? && model.pages.size.zero?, sobra.positive? ? 'o desfazer deixou sobras e elas foram apagadas' : 'ok')
      rescue StandardError => e
        res << { 'nome' => 'o arquivo voltou como estava', 'ok' => false, 'detalhe' => e.message }
      end

      def limpar_pasta(pasta)
        Dir.children(pasta).each { |f| File.delete(File.join(pasta, f)) }
        Dir.rmdir(pasta)
      rescue StandardError
        nil
      end

      def salvar_texto(texto)
        dir = Exportar.pasta_relatorios(Sketchup.active_model)
        caminho = File.join(dir, "marce-autoteste-#{Time.now.strftime('%Y%m%d-%H%M')}.txt")
        File.open(caminho, 'wb') { |f| f.write(texto) }
        caminho
      rescue StandardError => e
        "não foi possível salvar: #{e.message}"
      end
    end
  end
end
