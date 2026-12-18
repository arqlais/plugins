# planê.mob — horas de cada projeto, contadas sozinhas
#
# Conta o tempo em que você está mexendo no arquivo (desenhar, orbitar, selecionar, trocar de
# ferramenta) e pausa sozinho depois de alguns minutos parada. Separa por etapa:
#   modelagem    · o resto do trabalho no SketchUp
#   marcenaria   · janela da planê.mob aberta, ou um móvel da planê.mob selecionado ou em edição
#   detalhamento · arquivo do móvel (M01, P01…)
# O projeto é a pasta do arquivo (a pasta Marcenaria/Marmoraria conta como a do projeto), então
# M00, M01, M02… somam juntos.
#
# Segurança (BugSplat): os observadores só anotam números na memória; nada no modelo muda. A
# gravação é num arquivo nosso (horas.json na pasta de configurações), fora do clique, num timer.
module ArqLais
  module Marce
    module Horas
      ETAPAS = %w[modelagem marcenaria detalhamento].freeze
      PREF = 'ArqLais_Marce_Horas'.freeze
      PASTA_DO_PROJETO = /\A(marcenaria|marmoraria|detalhamento|m[oó]veis|executivo|sketchup|skp|3d|modelos?)\z/i.freeze
      GRAVAR_A_CADA = 60 # segundos de trabalho

      module_function

      # ------------------------------------------------------------ dados (fora do modelo)
      def arquivo_dados
        File.join(Util.pasta_usuario, 'horas.json')
      end

      def ler
        d = Util.ler_json(File.exist?(arquivo_dados) ? File.read(arquivo_dados, encoding: 'UTF-8') : '')
        d = {} unless d.is_a?(Hash)
        d['arquivos'] = {} unless d['arquivos'].is_a?(Hash)
        d
      rescue StandardError
        { 'arquivos' => {} }
      end

      def ocioso
        Sketchup.read_default(PREF, 'ocioso', 300).to_i.clamp(60, 1800)
      end

      def normaliza(caminho)
        File.expand_path(caminho.to_s).tr('\\', '/').downcase
      end

      # [nome do projeto, chave da pasta do projeto]
      def projeto_de(caminho)
        dir = File.dirname(File.expand_path(caminho.to_s))
        dir = File.dirname(dir) if File.basename(dir) =~ PASTA_DO_PROJETO
        [File.basename(dir), normaliza(dir)]
      end

      # ------------------------------------------------------------ contagem
      def pendente
        @pendente ||= {}
      end

      def atividade(model, agora = Time.now)
        return unless model
        t = agora.to_f
        ant = @ultimo
        @ultimo = t
        return unless ant
        dt = t - ant
        return if dt <= 0 || dt > ocioso
        k = model.path.to_s
        dia = agora.strftime('%Y-%m-%d')
        d = ((pendente[k] ||= {})[dia] ||= {})
        e = etapa_de(model, t)
        d[e] = d[e].to_f + dt
        @nao_gravado = @nao_gravado.to_f + dt
        agendar_gravar if @nao_gravado >= GRAVAR_A_CADA
      rescue StandardError
        nil
      end

      def etapa_de(model, t = Time.now.to_f)
        k = model.path.to_s
        return @etapa if @etapa && @etapa_k == k && t - @etapa_t.to_f < 5
        @etapa_k = k
        @etapa_t = t
        @etapa = calcular_etapa(model)
      end

      def calcular_etapa(model)
        return 'detalhamento' if Detalhar.arquivo_do_movel?(model)
        return 'marcenaria' if janela_marcenaria? || Util.movel_selecionado(model)
        caminho = model.active_path
        return 'marcenaria' if caminho && caminho.any? { |e| e.get_attribute(DICT, 'spec') }
        'modelagem'
      rescue StandardError
        'modelagem'
      end

      def janela_marcenaria?
        d = Dialogo.instance_variable_get(:@dlg)
        d && d.visible? ? true : false
      rescue StandardError
        false
      end

      # arquivo que acabou de ser salvo pela primeira vez: o tempo de antes vai para ele
      def salvo(model)
        k = model.path.to_s
        sem = pendente.delete('')
        return if sem.nil? || k.empty?
        alvo = (pendente[k] ||= {})
        sem.each { |dia, et| et.each { |e, s| (alvo[dia] ||= {})[e] = (alvo[dia] || {})[e].to_f + s } }
        agendar_gravar
      end

      def agendar_gravar
        return if @agendado
        @agendado = true
        tid = UI.start_timer(0, false) do
          UI.stop_timer(tid)
          @agendado = false
          gravar
        end
      end

      # lê de novo antes de somar (outro SketchUp aberto também grava aqui) e troca o arquivo de uma vez
      def gravar(final: false)
        sobra = pendente.select { |k, _| k.empty? && !final }
        lote = pendente.reject { |k, _| k.empty? && !final }
        @pendente = sobra
        @nao_gravado = 0
        return true if lote.empty?
        d = ler
        lote.each do |caminho, dias|
          chave = caminho.empty? ? '' : normaliza(caminho)
          a = (d['arquivos'][chave] ||= {})
          if caminho.empty?
            a['nome'] = 'arquivo sem salvar'
            a['projeto'] = 'sem projeto'
            a['pasta'] = ''
          else
            nome, pasta = projeto_de(caminho)
            a['nome'] = File.basename(caminho, '.*')
            a['caminho'] = caminho.tr('\\', '/')
            a['projeto'] = nome
            a['pasta'] = pasta
          end
          a['dias'] = {} unless a['dias'].is_a?(Hash)
          dias.each do |dia, et|
            alvo = (a['dias'][dia] ||= {})
            et.each { |e, s| alvo[e] = (alvo[e].to_f + s).round(1) }
          end
          a['ultimo'] = dias.keys.max if a['ultimo'].to_s < dias.keys.max.to_s
        end
        tmp = arquivo_dados + ".tmp#{Process.pid}"
        File.open(tmp, 'wb') { |f| f.write(Util.json(d)) }
        File.rename(tmp, arquivo_dados)
        true
      rescue StandardError
        # não perde o que não gravou: volta para a próxima vez
        lote&.each { |k, dias| dias.each { |dia, et| et.each { |e, s| ((pendente[k] ||= {})[dia] ||= {})[e] = ((pendente[k] || {})[dia] || {})[e].to_f + s } } }
        false
      end

      # apaga as horas de um projeto (pasta) ou de um arquivo
      def apagar(chave, tipo)
        gravar
        d = ler
        if tipo == 'projeto'
          d['arquivos'].reject! { |_k, a| a['pasta'].to_s == chave.to_s }
        else
          d['arquivos'].delete(chave.to_s)
        end
        File.open(arquivo_dados, 'wb') { |f| f.write(Util.json(d)) }
        true
      rescue StandardError
        false
      end

      # ------------------------------------------------------------ observadores
      class ObsModelo < Sketchup::ModelObserver
        def onTransactionCommit(m) Horas.atividade(m) end
        def onTransactionUndo(m) Horas.atividade(m) end
        def onTransactionRedo(m) Horas.atividade(m) end
        def onActivePathChanged(m) Horas.atividade(m) end
        def onPostSaveModel(m) Horas.salvo(m) end
      end

      class ObsVista < Sketchup::ViewObserver
        def onViewChanged(v) Horas.atividade(v.model) end
      end

      class ObsSelecao < Sketchup::SelectionObserver
        def onSelectionBulkChange(s) Horas.atividade(s.model) end
        def onSelectionCleared(s) Horas.atividade(s.model) end
        def onSelectionAdded(s, _e) Horas.atividade(s.model) end
      end

      class ObsFerramentas < Sketchup::ToolsObserver
        def onActiveToolChanged(t, _n, _i) Horas.atividade(t.model) end
        def onToolStateChanged(t, _n, _i, _s) Horas.atividade(t.model) end
      end

      class ObsApp < Sketchup::AppObserver
        def onNewModel(m) Horas.ligar(m) end
        def onOpenModel(m) Horas.ligar(m) end
        def onActivateModel(m) Horas.ligar(m) end
        def onQuit; Horas.gravar(final: true) end
        def expectsStartupModelNotifications; true; end
      end

      def ligar(model)
        return unless model
        @ligados ||= {}
        return if @ligados[model.object_id]
        @ligados[model.object_id] = true
        model.add_observer(ObsModelo.new)
        model.active_view.add_observer(ObsVista.new)
        model.selection.add_observer(ObsSelecao.new)
        model.tools.add_observer(ObsFerramentas.new)
        @ultimo = nil
      rescue StandardError
        nil
      end

      def observar
        return if @observando
        @observando = true
        Sketchup.add_observer(ObsApp.new)
        ligar(Sketchup.active_model)
      end

      # ------------------------------------------------------------ janela
      def estado
        gravar
        model = Sketchup.active_model
        caminho = model ? model.path.to_s : ''
        atual = caminho.empty? ? nil : normaliza(caminho)
        nome, pasta = caminho.empty? ? [nil, nil] : projeto_de(caminho)
        {
          'arquivos' => ler['arquivos'], 'atual' => atual, 'projeto_atual' => pasta, 'nome_projeto' => nome,
          'hoje' => Time.now.strftime('%Y-%m-%d'), 'ocioso' => ocioso, 'etapa' => model ? calcular_etapa(model) : nil,
          'arquivo_dados' => arquivo_dados
        }
      end

      def abrir
        if @dlg && @dlg.visible?
          @dlg.bring_to_front
          return
        end
        d = UI::HtmlDialog.new(dialog_title: 'planê.mob · horas', preferences_key: 'ArqLais_Marce_Horas', scrollable: true, resizable: true,
                               width: 440, height: 820, min_width: 380, min_height: 480, style: UI::HtmlDialog::STYLE_UTILITY)
        d.set_file(File.join(PASTA_UI, 'horas.html'))
        envia = -> { d.execute_script("Horas.receber(#{Util.json(estado)})") }
        d.add_action_callback('pronto') { |_c, _j| envia.call }
        d.add_action_callback('estado') { |_c, _j| envia.call }
        d.add_action_callback('ocioso') do |_c, j|
          v = (Util.ler_json(j) || {})['segundos'].to_i
          Sketchup.write_default(PREF, 'ocioso', v.clamp(60, 1800)) if v.positive?
          envia.call
        end
        d.add_action_callback('relatorio') { |_c, j| salvar_relatorio(Util.ler_json(j) || {}) }
        d.add_action_callback('apagar') do |_c, j|
          o = Util.ler_json(j) || {}
          tid = UI.start_timer(0, false) do
            UI.stop_timer(tid)
            pergunta = o['tipo'] == 'projeto' ? "Apagar as horas do projeto #{o['nome']}?" : "Apagar as horas do arquivo #{o['nome']}?"
            if UI.messagebox(pergunta + "\n\nIsso não mexe em nenhum arquivo do SketchUp, só no registro de horas.", MB_YESNO) == IDYES
              apagar(o['chave'], o['tipo'])
              envia.call if d.visible?
            end
          end
        end
        d.add_action_callback('plane') { |_c, j| mandar_para_plane(Util.ler_json(j) || {}) }
        d.set_on_closed { @dlg = nil if @dlg.equal?(d) }
        @dlg = d
        d.show
      end

      def salvar_relatorio(o)
        dir = File.join(Util.pasta_usuario, 'relatorios')
        Dir.mkdir(dir) unless File.directory?(dir)
        nome = Util.nome_arquivo("horas - #{o['projeto']} - #{Time.now.strftime('%Y-%m-%d')}")
        caminho = File.join(dir, nome + '.html')
        File.open(caminho, 'wb') { |f| f.write(o['html'].to_s) }
        UI.openURL('file:///' + caminho.tr('\\', '/'))
      rescue StandardError => e
        UI.messagebox("Não deu para salvar o relatório: #{e.message}")
      end

      # leva as horas do projeto para a planê (site): a página abre no navegador, onde você já está
      # logada, e pergunta em qual projeto lançar. Nada sai do computador sem você confirmar lá.
      def mandar_para_plane(o)
        dados = o['dados'].to_s
        return if dados.empty?
        UI.openURL("https://useplane.com.br/#/horas-sketchup?d=#{dados}")
      end
    end
  end
end
