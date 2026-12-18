# planê.mob — janela (UI::HtmlDialog) e ponte com a interface em JavaScript
module ArqLais
  module Marce
    module Dialogo
      @dlg = nil unless instance_variable_defined?(:@dlg)
      @ctx = {} unless instance_variable_defined?(:@ctx)

      module_function

      def abrir_novo(model)
        vol = Volume.ler(model)
        ctx = { modo: 'novo', volume: vol }
        msg = { 'tipo' => 'init', 'modo' => 'novo', 'versao' => VERSAO, 'padroes' => Exportar.ler_padroes, 'codigo' => Exportar.proximo_codigo(model) }
        if vol
          msg['volume'] = { 'L' => vol[:L].round(1), 'D' => vol[:D].round(1), 'H' => vol[:H].round(1),
                            'elevacao' => vol[:elevacao].round, 'tipoSugerido' => Volume.tipo_sugerido(vol) }
          cuba = Volume.detectar_cuba(model, Volume.transformacao(vol), vol[:L], vol[:D], vol[:H])
          msg['cuba'] = cuba if cuba
        else
          moveis = lista_moveis(model)
          msg['moveis'] = moveis unless moveis.empty?
        end
        mostrar(ctx, msg)
      end

      # Móveis da planê.mob no arquivo, para a tela de início (editar um ou gerar relatório de vários)
      def lista_moveis(model)
        Util.moveis_do_modelo(model).map do |g|
          spec = Util.ler_json(g.get_attribute(DICT, 'spec') || '{}') || {}
          rel = g.get_attribute(DICT, 'relatorio').to_s
          { 'id' => g.persistent_id, 'codigo' => spec['codigo'].to_s, 'nome' => (spec['nome'] || g.name).to_s,
            'tipo' => spec['tipo'].to_s, 'comodo' => spec['comodo'].to_s,
            'L' => spec['L'].to_f.round, 'D' => spec['D'].to_f.round, 'H' => spec['H'].to_f.round,
            'prancha' => !rel.empty? && File.exist?(rel) }
        end.sort_by { |x| [x['codigo'].empty? ? 'ZZZ' : x['codigo'], x['nome']] }
      rescue StandardError => e
        puts "planê.mob: lista de móveis: #{e.message}"
        []
      end

      def moveis_para_caderno(model)
        Util.moveis_do_modelo(model).map do |g|
          spec = Util.ler_json(g.get_attribute(DICT, 'spec') || '{}') || {}
          b = g.bounds
          { 'id' => g.persistent_id, 'spec' => spec,
            'pos' => { 'x' => b.min.x.to_mm.round, 'y' => b.min.y.to_mm.round, 'z' => b.min.z.to_mm.round,
                       'dx' => b.width.to_mm.round, 'dy' => b.height.to_mm.round, 'dz' => b.depth.to_mm.round } }
        end
      rescue StandardError => e
        puts "planê.mob: caderno: #{e.message}"
        []
      end

      # planta vista de cima com as posições (a câmera volta para onde estava)
      def mapa_seguro(model)
        view = model.active_view
        cam = view.camera
        salva = [cam.eye, cam.target, cam.up, cam.perspective?, (cam.perspective? ? cam.fov : nil), (cam.perspective? ? nil : cam.height)]
        Exportar.capturar_mapa(model, view, nil)
      rescue StandardError
        nil
      ensure
        if view && salva
          novo = Sketchup::Camera.new(salva[0], salva[1], salva[2], salva[3])
          novo.fov = salva[4] if salva[4]
          novo.height = salva[5] if salva[5]
          view.camera = novo
        end
      end

      def movel_por_id(model, id)
        Util.moveis_do_modelo(model).find { |g| g.persistent_id == id.to_i }
      end

      # relatório de vários móveis: um de cada vez (fotos, pranchas, salva e abre no navegador)
      def proximo_do_lote
        model = Sketchup.active_model
        g = nil
        g = movel_por_id(model, @lote[:fila].shift) while g.nil? && !@lote[:fila].empty?
        unless g
          n = @lote[:feitos]
          @lote = nil
          enviar('tipo' => 'aviso', 'msg' => n.zero? ? 'Nenhum relatório gerado' : "#{n} relatório(s) gerado(s) e aberto(s) no navegador")
          return
        end
        @lote[:atual] += 1
        abrir_edicao(g, relatorio: true, lote: { 'i' => @lote[:atual], 'n' => @lote[:total] })
      end

      def abrir_edicao(grupo, relatorio: false, lote: nil)
        spec = Util.ler_json(grupo.get_attribute(DICT, 'spec'))
        msg = { 'tipo' => 'init', 'modo' => 'editar', 'versao' => VERSAO, 'spec' => spec, 'padroes' => Exportar.ler_padroes, 'id' => grupo.persistent_id }
        rel = grupo.get_attribute(DICT, 'relatorio').to_s
        msg['prancha'] = rel if !rel.empty? && File.exist?(rel)
        if relatorio
          msg['acao'] = 'relatorio'
          msg['lote'] = lote if lote
          msg['imagens'] = Exportar.capturar_imagens(Sketchup.active_model, grupo)
        end
        mostrar({ modo: 'editar', grupo: grupo }, msg)
      end

      def ler_projeto(model)
        Util.ler_json(model.get_attribute(DICT, 'projeto') || '{}')
      end

      def mostrar(ctx, msg)
        msg = msg.merge('projeto' => ler_projeto(Sketchup.active_model), 'arquivo' => File.basename(Sketchup.active_model.path.to_s))
        msg = msg.merge('regras' => Biblioteca.regras)
        erro_regras = Biblioteca.erro_regras_novo
        msg = msg.merge('avisoRegras' => "Suas regras das ferragens têm um erro de digitação; usei as regras de fábrica até você corrigir (#{erro_regras})") if erro_regras
        novidades = Aviso.nao_vistas
        unless novidades.empty?
          msg = msg.merge('novidades' => novidades)
          Aviso.marcar_vista
        end
        @ctx = ctx
        @msg_init = msg
        if @dlg && @dlg.visible?
          enviar(msg)
          @dlg.bring_to_front
          # volta no tamanho normal (não na tela toda), a não ser que a pessoa tenha escolhido tela cheia
          @dlg.execute_script('window.App && App.janelaAjustar && App.janelaAjustar()')
          return
        end
        @dlg = criar
        @dlg.show
      end

      # tela cheia só quando escolhida; no normal, se a janela estiver do tamanho da tela (maximizada
      # ou maior que um notebook), volta para um tamanho que cabe, centralizada
      def ajustar_janela(d, op)
        sw = op['sw'].to_i
        sh = op['sh'].to_i
        return if sw < 600 || sh < 400
        if op['acao'] == 'cheia'
          d.set_position(op['sx'].to_i, op['sy'].to_i)
          d.set_size(sw, sh)
          return
        end
        grande = op['w'].to_i >= sw - 40 || op['h'].to_i >= sh - 40
        return unless op['forcar'] || grande
        d.set_size([[1320, sw - 80].min, 900].max.clamp(600, sw), [[860, sh - 70].min, 560].max.clamp(400, sh))
        d.center
      rescue StandardError => e
        puts "planê.mob: janela #{e.message}"
      end

      def fotos_da_prancha_depois(grupo)
        UI.stop_timer(@tid_fotos) if @tid_fotos
        @tid_fotos = UI.start_timer(4, false) do
          UI.stop_timer(@tid_fotos) if @tid_fotos
          @tid_fotos = nil
          begin
            Exportar.atualizar_prancha(Sketchup.active_model, grupo) if grupo.valid?
          rescue StandardError => e
            puts "planê.mob: fotos da prancha #{e.message}"
          end
        end
      end

      def criar
        d = UI::HtmlDialog.new(
          dialog_title: 'planê.mob · marcenaria paramétrica',
          preferences_key: 'ArqLais_Marce_Janela',
          scrollable: false, resizable: true,
          width: 1280, height: 800, min_width: 900, min_height: 560,
          style: UI::HtmlDialog::STYLE_DIALOG
        )
        d.set_file(File.join(PASTA_UI, 'index.html'))
        # toda resposta da janela passa por aqui: um erro (arquivo aberto no Excel, disco cheio...) vira
        # um aviso na janela em vez de deixar a tela esperando para sempre
        dono = self
        d.define_singleton_method(:add_action_callback) do |nome, &blk|
          super(nome) do |c, j|
            begin
              blk.call(c, j)
            rescue StandardError => e
              puts "planê.mob #{nome}: #{e.class}: #{e.message}\n#{Array(e.backtrace).first(3).join("\n")}"
              msg = e.is_a?(Errno::EACCES) ? 'o arquivo está aberto em outro programa (feche e tente de novo)' : e.message
              msg = 'o disco está cheio' if e.is_a?(Errno::ENOSPC)
              dono.enviar('tipo' => 'aviso', 'msg' => "Não foi possível concluir: #{msg}")
            end
          end
        end

        d.add_action_callback('pronto') { |_c, _j| enviar(@msg_init) if @msg_init }

        d.add_action_callback('cancelar') { |_c, _j| d.close }

        d.add_action_callback('abrirRodape') { |_c, _j| Rodape.abrir }

        d.add_action_callback('abrirCentral') { |_c, _j| Central.abrir }
        d.add_action_callback('abrirHoras') { |_c, _j| Horas.abrir }

        d.add_action_callback('abrirDetalhar') { |_c, _j| Detalhar.abrir }

        d.add_action_callback('abrirFerramenta') { |_c, j| Ferramentas.abrir((Util.ler_json(j) || {})['ferr']) }

        d.add_action_callback('fazerFuro') do |_c, _j|
          # o timer é parado antes da janela de opções abrir (senão ele repete enquanto ela está aberta)
          tid = UI.start_timer(0, false) do
            UI.stop_timer(tid)
            Recorte.executar
          end
        end

        d.add_action_callback('janela') { |_c, j| ajustar_janela(d, Util.ler_json(j) || {}) }

        d.add_action_callback('gerar') do |_c, j|
          dados = Util.ler_json(j)
          model = Sketchup.active_model
          begin
            # fecha edições de grupo abertas: o móvel é sempre gerado no nível do modelo
            guarda = 0
            while model.active_path && !model.active_path.empty? && guarda < 20
              model.close_active
              guarda += 1
            end
            alvo = if @ctx[:modo] == 'editar' && @ctx[:grupo] && @ctx[:grupo].valid?
                     { grupo: @ctx[:grupo] }
                   else
                     vol = @ctx[:volume]
                     vol && vol[:entidade] && !vol[:entidade].valid? ? { ancora: vol } : { ancora: vol, volume: vol && vol[:entidade] }
                   end
            grupo, erros = Construtor.gerar(model, dados, alvo)
            @ctx = { modo: 'editar', grupo: grupo, volume: @ctx[:volume] }
            model.selection.clear
            model.selection.add(grupo)
            imagens = dados['relatorio'] ? Exportar.capturar_imagens(model, grupo) : nil
            txt = erros.zero? ? 'Móvel gerado no modelo' : "Móvel gerado (#{erros} peça(s) com problema — veja o Console Ruby)"
            # móvel com relatório já salvo: a prancha aberta no navegador se atualiza sozinha
            # na hora só os dados (rápido); as fotos novas saem uma vez, quando a pessoa para de mexer
            prancha = !dados['relatorio'] && Exportar.atualizar_prancha(model, grupo, capturar: false)
            fotos_da_prancha_depois(grupo) if prancha
            txt += ' · prancha atualizada' if prancha
            enviar('tipo' => 'gerado', 'ok' => true, 'msg' => txt, 'relatorio' => dados['relatorio'] ? true : false, 'imagens' => imagens, 'id' => grupo.persistent_id)
          rescue StandardError => e
            puts "planê.mob: #{e.class}: #{e.message}\n#{e.backtrace.first(5).join("\n")}"
            enviar('tipo' => 'gerado', 'ok' => false, 'msg' => "Não foi possível gerar: #{e.message}")
          end
        end

        d.add_action_callback('detectarCuba') do |_c, j|
          dados = Util.ler_json(j)
          model = Sketchup.active_model
          t = nil
          if @ctx[:grupo] && @ctx[:grupo].valid?
            t = Util.transformacao_mundo(@ctx[:grupo])
          elsif @ctx[:volume]
            t = Volume.transformacao(@ctx[:volume])
          end
          if t
            spec_h = (dados['H'] || (@ctx[:volume] && @ctx[:volume][:H]) || 900).to_f
            cuba = Volume.detectar_cuba(model, t, dados['L'].to_f, dados['D'].to_f, spec_h)
            enviar('tipo' => 'cuba', 'cuba' => cuba, 'msg' => cuba ? nil : 'Nenhuma cuba encontrada sobre o volume (o nome do componente precisa conter "cuba" ou "pia").')
          else
            enviar('tipo' => 'cuba', 'cuba' => nil, 'msg' => 'Selecione um volume no modelo para detectar a cuba.')
          end
        end

        d.add_action_callback('salvarRelatorio') do |_c, j|
          dados = Util.ler_json(j)
          begin
            grupo = @ctx && @ctx[:grupo] && @ctx[:grupo].valid? ? @ctx[:grupo] : nil
            caminho = Exportar.salvar_relatorio(Sketchup.active_model, dados['html'], dados['nome'], dados['dados'], grupo, abrir: false)
            @ultima_prancha = caminho
            if @lote
              @lote[:feitos] += 1
              Util.abrir_no_navegador(caminho)
              UI.start_timer(0.4, false) { proximo_do_lote }
            else
              enviar('tipo' => 'pranchaSalva', 'caminho' => caminho, 'ligada' => grupo ? true : false)
            end
          rescue StandardError => e
            @lote = nil
            enviar('tipo' => 'aviso', 'msg' => "Não foi possível salvar o relatório: #{e.message}")
          end
        end

        # ---------------- caderno do ambiente (todos os móveis do arquivo) e projeto para editar fora do SketchUp
        d.add_action_callback('pedirCaderno') do |_c, _j|
          model = Sketchup.active_model
          enviar('tipo' => 'caderno', 'moveis' => moveis_para_caderno(model), 'mapa' => mapa_seguro(model), 'caderno' => Util.ler_json(model.get_attribute(DICT, 'caderno') || '{}'))
        end

        d.add_action_callback('salvarCaderno') do |_c, j|
          model = Sketchup.active_model
          if j.to_s.length < 2_000_000
            # junto da última ação (não enche o Ctrl+Z com um passo por anotação)
            model.start_operation('planê.mob: caderno', true, false, true)
            model.set_attribute(DICT, 'caderno', j.to_s)
            model.commit_operation
          end
        end

        d.add_action_callback('exportarProjeto') do |_c, j|
          dados = Util.ler_json(j) || {}
          model = Sketchup.active_model
          nome = File.basename(model.path.to_s, '.skp')
          nome = 'projeto' if nome.empty?
          caminho = UI.savepanel('Salvar projeto para editar no site', '', "#{nome}.planemob.json")
          if caminho
            caminho += '.json' unless caminho =~ /\.json\z/i
            pacote = { 'marce' => 'projeto', 'versao' => VERSAO, 'arquivo' => File.basename(model.path.to_s), 'projeto' => ler_projeto(model),
                       'moveis' => moveis_para_caderno(model).map { |m| m.reject { |k, _| k == 'pos' }.merge('pos' => m['pos']) },
                       'caderno' => Util.ler_json(model.get_attribute(DICT, 'caderno') || '{}') }
            pacote['moveis'].each { |m| m['spec'] = dados['spec'] if dados['id'] && m['id'] == dados['id'] && dados['spec'] }
            File.open(caminho, 'wb') { |f| f.write(JSON.pretty_generate(pacote)) }
            enviar('tipo' => 'aviso', 'msg' => "Projeto salvo com #{pacote['moveis'].length} móvel(is). Abra no site para editar sem o SketchUp.")
          end
        end

        d.add_action_callback('importarProjeto') do |_c, _j|
          caminho = UI.openpanel('Abrir projeto editado no site', '', 'Projeto planê.mob|*.json||')
          if caminho
            pacote = Util.ler_json(File.read(caminho, encoding: 'UTF-8')) || {}
            if pacote['marce'] == 'projeto' && pacote['moveis'].is_a?(Array)
              enviar('tipo' => 'importarProjeto', 'moveis' => pacote['moveis'], 'caderno' => pacote['caderno'], 'projeto' => pacote['projeto'])
            else
              enviar('tipo' => 'aviso', 'msg' => 'Esse arquivo não é um projeto da planê.mob.')
            end
          end
        end

        # cozinha inteira: cria vários móveis, cada um na parede certa (posição em mm e giro em graus)
        d.add_action_callback('gerarAmbiente') do |_c, j|
          dados = Util.ler_json(j) || {}
          model = Sketchup.active_model
          feitos = 0
          model.start_operation('planê.mob: montar ambiente', true)
          begin
            (dados['itens'] || []).each do |it|
              g, = Construtor.gerar(model, it, {}, operacao: false)
              next unless g
              pos = it['pos'] || {}
              rot = Geom::Transformation.rotation(ORIGIN, Z_AXIS, pos['rot'].to_f.degrees)
              # o canto (x, y) da caixa girada vai para a posição pedida
              b0 = g.bounds
              g.transform!(rot)
              b1 = g.bounds
              alvo = Geom::Point3d.new(Util.mm(pos['x'].to_f), Util.mm(pos['y'].to_f), b0.min.z)
              g.transform!(Geom::Transformation.translation(alvo - Geom::Point3d.new(b1.min.x, b1.min.y, b1.min.z)))
              feitos += 1
            end
            model.commit_operation
            erro = nil
          rescue StandardError => e
            model.abort_operation
            erro = e.message
            puts "planê.mob: montar ambiente: #{e.message}"
          end
          enviar('tipo' => 'aviso', 'msg' => erro ? "Nada foi criado (desfeito por segurança): #{erro}" : "#{feitos} móvel(is) criado(s) no modelo. Selecione um e clique na planê.mob para ajustar.")
        end

        # regera vários móveis de uma vez (vindos do site), cada um no seu lugar
        d.add_action_callback('gerarLote') do |_c, j|
          dados = Util.ler_json(j) || {}
          model = Sketchup.active_model
          feitos = 0
          faltam = []
          erro = nil
          # procura os móveis uma vez só (não varre o modelo inteiro para cada um)
          por_id = {}
          Util.moveis_do_modelo(model).each { |m| por_id[m.persistent_id] = m }
          model.start_operation('planê.mob: atualizar móveis do site', true)
          begin
            (dados['itens'] || []).each do |it|
              g = por_id[it['id'].to_i]
              unless g
                faltam << (it.dig('spec', 'nome') || 'móvel').to_s
                next
              end
              Construtor.gerar(model, it, { grupo: g }, operacao: false)
              feitos += 1
            end
            model.set_attribute(DICT, 'caderno', dados['caderno'].to_json) if dados['caderno'].is_a?(Hash)
            model.set_attribute(DICT, 'projeto', dados['projeto'].to_json) if dados['projeto'].is_a?(Hash)
            model.commit_operation
          rescue StandardError => e
            model.abort_operation
            erro = e.message
            puts "planê.mob: atualizar do site: #{e.message}"
          end
          next enviar('tipo' => 'aviso', 'msg' => "Nada foi atualizado (desfeito por segurança): #{erro}") if erro
          enviar('tipo' => 'aviso', 'msg' => "#{feitos} móvel(is) atualizado(s) com o que foi editado no site" + (faltam.empty? ? '' : " · não encontrados neste arquivo: #{faltam.join(', ')}"))
        end

        # ---------------- móveis do arquivo (tela de início)
        d.add_action_callback('editarMovel') do |_c, j|
          dados = Util.ler_json(j) || {}
          g = movel_por_id(Sketchup.active_model, dados['id'])
          if g
            Sketchup.active_model.selection.clear
            Sketchup.active_model.selection.add(g)
            abrir_edicao(g)
          else
            enviar('tipo' => 'aviso', 'msg' => 'Esse móvel não está mais no modelo')
          end
        end

        d.add_action_callback('relatorioMoveis') do |_c, j|
          dados = Util.ler_json(j) || {}
          ids = Array(dados['ids'])
          unless ids.empty?
            @lote = { fila: ids.dup, total: ids.length, atual: 0, feitos: 0 }
            proximo_do_lote
          end
        end

        # ---------------- minha biblioteca de ferragens (.skp)
        d.add_action_callback('bibListar') do |_c, _j|
          if Biblioteca.fabrica_pendente? && !@baixando_fabrica && !@fabrica_tentada
            # primeira vez: baixa e importa as ferragens que vêm com a planê.mob (uma tentativa por sessão:
            # sem internet ou com um arquivo faltando, não fica tentando a cada vez que a janela abre)
            @baixando_fabrica = true
            @fabrica_tentada = true
            enviar('tipo' => 'biblioteca', 'itens' => Biblioteca.para_janela, 'fabrica' => 'baixando')
            Biblioteca.baixar_fabrica do |_ok, erros|
              novos = Biblioteca.importar_fabrica(Sketchup.active_model)
              @baixando_fabrica = false
              enviar('tipo' => 'biblioteca', 'itens' => Biblioteca.para_janela, 'fabrica' => 'pronta', 'novosFabrica' => novos.length, 'erros' => erros)
            end
          else
            enviar('tipo' => 'biblioteca', 'itens' => Biblioteca.para_janela)
          end
        end

        d.add_action_callback('bibAnexar') do |_c, j|
          dados = Util.ler_json(j)
          cat = dados['categoria']
          begin
            # a janela de escolher arquivo abre antes; o resto não deixa rastro no modelo
            dir = dados['modo'] == 'pasta' ? UI.select_directory(title: 'Pasta com os arquivos .skp das ferragens') : nil
            arq = %w[selecao pasta partes].include?(dados['modo']) ? nil : UI.openpanel('Escolha o arquivo do SketchUp da ferragem', '', 'SketchUp|*.skp||')
            r = Biblioteca.sem_mexer_no_modelo(Sketchup.active_model) do
              case dados['modo']
              when 'selecao' then Biblioteca.anexar_selecao(cat)
              when 'pasta' then dir ? Biblioteca.anexar_pasta(dir, cat) : nil
              when 'partes' then Biblioteca.anexar_partes(dados['arquivo'].to_s, dados['indices'] || [], cat)
              else arq ? Biblioteca.anexar_arquivo(arq, cat) : nil
              end
            end
            enviar('tipo' => 'biblioteca', 'itens' => Biblioteca.para_janela, 'anexo' => r) if r
          rescue StandardError => e
            puts "planê.mob: biblioteca: #{e.class}: #{e.message}"
            enviar('tipo' => 'aviso', 'msg' => "Não foi possível anexar: #{e.message}")
          end
        end

        # ---------------- minhas texturas (imagens)
        d.add_action_callback('texListar') { |_c, _j| enviar('tipo' => 'texturas', 'itens' => Texturas.para_janela) }

        d.add_action_callback('texAnexar') do |_c, j|
          dados = Util.ler_json(j)
          begin
            novos = dados['modo'] == 'pasta' ? Texturas.anexar_pasta : Texturas.anexar_arquivo
            enviar('tipo' => 'texturas', 'itens' => Texturas.para_janela, 'novos' => novos) if novos
          rescue StandardError => e
            enviar('tipo' => 'aviso', 'msg' => "Não foi possível anexar a textura: #{e.message}")
          end
        end

        d.add_action_callback('texEditar') do |_c, j|
          dados = Util.ler_json(j)
          Texturas.editar(dados)
          enviar('tipo' => 'texturas', 'itens' => Texturas.para_janela, 'silencioso' => dados['silencioso'] ? true : false)
        end

        d.add_action_callback('texRemover') do |_c, j|
          Texturas.remover(Util.ler_json(j)['id'])
          enviar('tipo' => 'texturas', 'itens' => Texturas.para_janela)
        end

        d.add_action_callback('bibEditar') do |_c, j|
          Biblioteca.editar(Util.ler_json(j))
          enviar('tipo' => 'biblioteca', 'itens' => Biblioteca.para_janela)
        end

        d.add_action_callback('bibRemover') do |_c, j|
          Biblioteca.remover(Util.ler_json(j)['id'])
          enviar('tipo' => 'biblioteca', 'itens' => Biblioteca.para_janela)
        end

        d.add_action_callback('pedirFotos') do |_c, _j|
          grupo = @ctx && @ctx[:grupo]
          imagens = nil
          begin
            imagens = Exportar.capturar_imagens(Sketchup.active_model, grupo) if grupo && grupo.valid?
          rescue StandardError => e
            puts "planê.mob: fotos do relatório: #{e.message}"
          end
          enviar('tipo' => 'fotos', 'imagens' => imagens)
        end

        d.add_action_callback('abrirPrancha') do |_c, _j|
          grupo = @ctx && @ctx[:grupo]
          caminho = grupo && grupo.valid? ? grupo.get_attribute(DICT, 'relatorio').to_s : ''
          caminho = @ultima_prancha.to_s if caminho.empty? || !File.exist?(caminho)
          if !caminho.empty? && File.exist?(caminho)
            Util.abrir_no_navegador(caminho)
          else
            enviar('tipo' => 'aviso', 'msg' => 'Ainda não há prancha salva para este móvel.')
          end
        end

        d.add_action_callback('atualizarPrancha') do |_c, _j|
          grupo = @ctx && @ctx[:grupo]
          caminho = grupo && grupo.valid? ? Exportar.atualizar_prancha(Sketchup.active_model, grupo) : nil
          if caminho
            enviar('tipo' => 'salvo', 'msg' => 'Prancha atualizada: a página aberta no navegador se redesenha sozinha.')
          else
            enviar('tipo' => 'aviso', 'msg' => 'Este móvel ainda não tem prancha salva: gere o relatório uma vez para ligar a prancha ao móvel.')
          end
        end

        d.add_action_callback('salvarCsv') do |_c, j|
          dados = Util.ler_json(j)
          caminho = Exportar.salvar_csv(dados['csv'], dados['nome'])
          enviar('tipo' => 'salvo', 'msg' => "Lista salva em #{caminho}") if caminho
        end

        d.add_action_callback('salvarProjeto') do |_c, j|
          dados = Util.ler_json(j)
          model = Sketchup.active_model
          if dados['projeto'].is_a?(Hash)
            model.start_operation('planê.mob: dados do projeto', true, false, true) # transparente: não vira passo do Ctrl+Z
            model.set_attribute(DICT, 'projeto', Util.json(dados['projeto']))
            model.commit_operation
          end
        end

        d.add_action_callback('salvarPadroes') do |_c, j|
          dados = Util.ler_json(j)
          Exportar.salvar_padroes(dados['padroes'])
        end

        d.add_action_callback('verificarAtualizacao') do |_c, _j|
          Atualizar.verificar do |info, erro|
            if info
              enviar('tipo' => 'atualizacao', 'atual' => VERSAO, 'versao' => info['versao'], 'nova' => info['nova'], 'notas' => info['notas'] || [])
            else
              enviar('tipo' => 'atualizacao', 'atual' => VERSAO, 'erro' => erro.to_s)
            end
          end
        end

        d.add_action_callback('atualizar') do |_c, j|
          dados = Util.ler_json(j)
          Atualizar.verificar do |info, erro|
            if info.nil? || !info['nova']
              enviar('tipo' => 'aviso', 'msg' => info ? "Você já está na versão mais nova (#{VERSAO})." : "Não foi possível verificar: #{erro}")
              next
            end
            enviar('tipo' => 'aviso', 'msg' => "Baixando a versão #{info['versao']}…")
            Atualizar.instalar(info) do |ok, msg|
              if ok
                # reabre a janela com a versão nova mantendo o que estava na tela
                ctx = @ctx
                init = (@msg_init || {}).merge('spec' => dados['spec'], 'modo' => ctx[:modo] || 'novo', 'versao' => VERSAO, 'avisoAtualizado' => msg)
                init.delete('acao')
                @dlg.close if @dlg
                @dlg = nil
                UI.start_timer(0.3, false) { Dialogo.mostrar(ctx, init) }
              else
                enviar('tipo' => 'aviso', 'msg' => msg)
              end
            end
          end
        end

        d.set_on_closed { @dlg = nil if @dlg.equal?(d) }
        d
      end

      def enviar(msg)
        return unless @dlg
        @dlg.execute_script("App.receber(#{Util.json(msg)})")
      end
    end
  end
end
