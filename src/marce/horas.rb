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
# Além do total por dia, guarda os trechos (de que hora a que hora, em qual arquivo, etapa, cena e
# ambiente), as paradas que não contaram, e os prazos de entrega de cada projeto. Ao abrir um
# arquivo que já tem horas, mostra o resumo do projeto.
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
      DIAS_DE_TRECHOS = 93 # trechos e paradas guardados (o total por dia fica para sempre)
      DIAS_NA_JANELA = 35
      PARADA_MAXIMA = 4 * 3600 # mais que isso (fechou o dia com o SketchUp aberto) nem conta como parada

      module_function

      # ------------------------------------------------------------ dados (fora do modelo)
      def arquivo_dados
        File.join(Util.pasta_usuario, 'horas.json')
      end

      def ler
        d = Util.ler_json(File.exist?(arquivo_dados) ? File.read(arquivo_dados, encoding: 'UTF-8') : '')
        d = {} unless d.is_a?(Hash)
        %w[arquivos trechos paradas projetos].each { |c| d[c] = {} unless d[c].is_a?(Hash) }
        d
      rescue StandardError
        { 'arquivos' => {}, 'trechos' => {}, 'paradas' => {}, 'projetos' => {} }
      end

      # troca o arquivo de uma vez (nunca fica pela metade)
      def escrever(d)
        tmp = arquivo_dados + ".tmp#{Process.pid}"
        File.open(tmp, 'wb') { |f| f.write(Util.json(d)) }
        File.rename(tmp, arquivo_dados)
      end

      def pessoa
        v = Sketchup.read_default(PREF, 'pessoa', '').to_s.strip
        return v unless v.empty?
        u = ENV['USERNAME'].to_s.strip
        u.empty? ? 'você' : u.capitalize
      end

      def resumo_ao_abrir?
        Sketchup.read_default(PREF, 'resumo', true) ? true : false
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
        return if dt <= 0
        if dt > ocioso
          fechar_trecho
          parada(ant, t)
          return
        end
        k = model.path.to_s
        dia = agora.strftime('%Y-%m-%d')
        d = ((pendente[k] ||= {})[dia] ||= {})
        e = etapa_de(model, t)
        d[e] = d[e].to_f + dt
        cena, amb = @cena.to_s, @ambiente.to_s
        ag = (agregado[k] ||= { 'cenas' => {}, 'ambientes' => {} })
        ag['cenas'][cena] = ag['cenas'][cena].to_f + dt unless cena.empty?
        ag['ambientes'][amb] = ag['ambientes'][amb].to_f + dt unless amb.empty?
        marcar_trecho(k, e, cena, amb, ant, t)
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
        @cena = cena_de(model)
        @ambiente = ambiente_de(model)
        @etapa = calcular_etapa(model)
      end

      # a cena em que você está (o "desenho": planta, vista, corte…)
      def cena_de(model)
        pg = model.pages.selected_page
        pg ? pg.name.to_s : ''
      rescue StandardError
        ''
      end

      # o grupo/componente que você está editando, ou o móvel selecionado (cozinha, quarto, painel…)
      def ambiente_de(model)
        caminho = model.active_path
        e = caminho && caminho.first
        e ||= Util.movel_selecionado(model)
        return '' unless e
        n = e.name.to_s.strip
        n = e.definition.name.to_s.strip if n.empty? && e.is_a?(Sketchup::ComponentInstance)
        n
      rescue StandardError
        ''
      end

      def agregado
        @agregado ||= {}
      end

      def trechos_pendentes
        @trechos_pendentes ||= []
      end

      def paradas_pendentes
        @paradas_pendentes ||= []
      end

      def mesmo_dia?(a, b)
        Time.at(a).strftime('%Y%m%d') == Time.at(b).strftime('%Y%m%d')
      end

      # junta com o trecho aberto quando é o mesmo arquivo, etapa, cena e ambiente
      def marcar_trecho(k, e, cena, amb, ini, fim)
        tr = @trecho
        if tr && tr['k'] == k && tr['e'] == e && tr['c'] == cena && tr['a'] == amb && tr['fim'] >= ini - 1 && mesmo_dia?(tr['ini'], fim)
          tr['fim'] = fim
        else
          fechar_trecho
          ini = fim unless mesmo_dia?(ini, fim)
          @trecho = { 'k' => k, 'e' => e, 'c' => cena, 'a' => amb, 'ini' => ini, 'fim' => fim }
        end
      end

      def fechar_trecho
        trechos_pendentes << @trecho if @trecho
        @trecho = nil
      end

      def parada(ini, fim)
        return if fim - ini > PARADA_MAXIMA || !mesmo_dia?(ini, fim)
        paradas_pendentes << [ini.round, fim.round]
        agendar_gravar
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
        if (ag = agregado.delete(''))
          alvo_ag = (agregado[k] ||= { 'cenas' => {}, 'ambientes' => {} })
          ag.each { |c, v| v.each { |n, s| alvo_ag[c][n] = alvo_ag[c][n].to_f + s } }
        end
        trechos_pendentes.each { |tr| tr['k'] = k if tr['k'].empty? }
        @trecho['k'] = k if @trecho && @trecho['k'].empty?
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
        fechar_trecho if final
        sobra = pendente.select { |k, _| k.empty? && !final }
        lote = pendente.reject { |k, _| k.empty? && !final }
        ag_sobra = agregado.select { |k, _| k.empty? && !final }
        ag_lote = agregado.reject { |k, _| k.empty? && !final }
        trs = trechos_pendentes.reject { |tr| tr['k'].empty? && !final }
        aberto = @trecho && !(@trecho['k'].empty? && !final) && @trecho['fim'] != @aberto_gravado ? @trecho : nil
        pars = paradas_pendentes.dup
        @pendente = sobra
        @agregado = ag_sobra
        @trechos_pendentes = trechos_pendentes - trs
        @paradas_pendentes = []
        @nao_gravado = 0
        return true if lote.empty? && trs.empty? && aberto.nil? && pars.empty?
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
        ag_lote.each do |caminho, ag|
          a = d['arquivos'][caminho.empty? ? '' : normaliza(caminho)]
          next unless a
          ag.each do |c, v|
            a[c] = {} unless a[c].is_a?(Hash)
            v.each { |n, s| a[c][n] = (a[c][n].to_f + s).round(1) }
          end
        end
        (trs + [aberto].compact).each { |tr| guardar_trecho(d, tr) }
        pars.each do |ini, fim|
          l = (d['paradas'][Time.at(ini).strftime('%Y-%m-%d')] ||= [])
          l << [ini, fim] unless l.any? { |p| p[0] == ini }
        end
        podar(d)
        escrever(d)
        @aberto_gravado = aberto['fim'] if aberto
        true
      rescue StandardError
        # não perde o que não gravou: volta para a próxima vez
        lote&.each { |k, dias| dias.each { |dia, et| et.each { |e, s| ((pendente[k] ||= {})[dia] ||= {})[e] = ((pendente[k] || {})[dia] || {})[e].to_f + s } } }
        ag_lote&.each { |k, ag| ag.each { |c, v| v.each { |n, s| a = (agregado[k] ||= { 'cenas' => {}, 'ambientes' => {} }); a[c][n] = a[c][n].to_f + s } } }
        @trechos_pendentes = (trs || []) + trechos_pendentes
        @paradas_pendentes = (pars || []) + paradas_pendentes
        false
      end

      # um trecho é [início, fim, arquivo, etapa, cena, ambiente]; o aberto é regravado no lugar
      def guardar_trecho(d, tr)
        chave = tr['k'].empty? ? '' : normaliza(tr['k'])
        ini = tr['ini'].round
        l = (d['trechos'][Time.at(ini).strftime('%Y-%m-%d')] ||= [])
        linha = [ini, tr['fim'].round, chave, tr['e'], tr['c'], tr['a']]
        i = l.index { |x| x[0] == ini && x[2] == chave }
        i ? l[i] = linha : l << linha
      end

      def podar(d)
        limite = (Time.now - DIAS_DE_TRECHOS * 86_400).strftime('%Y-%m-%d')
        %w[trechos paradas].each { |c| d[c].reject! { |dia, _| dia < limite } }
      end

      # apaga as horas de um projeto (pasta) ou de um arquivo
      def apagar(chave, tipo)
        gravar
        d = ler
        if tipo == 'projeto'
          fora = d['arquivos'].select { |_k, a| a['pasta'].to_s == chave.to_s }.keys
          d['arquivos'].reject! { |k, _a| fora.include?(k) }
          d['projetos'].delete(chave.to_s)
        else
          fora = [chave.to_s]
          d['arquivos'].delete(chave.to_s)
        end
        d['trechos'].each_value { |l| l.reject! { |x| fora.include?(x[2]) } }
        escrever(d)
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
        def onOpenModel(m) Horas.ligar(m); Horas.resumo_ao_abrir(m) end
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
        d = ler
        limite = (Time.now - DIAS_NA_JANELA * 86_400).strftime('%Y-%m-%d')
        {
          'arquivos' => d['arquivos'], 'atual' => atual, 'projeto_atual' => pasta, 'nome_projeto' => nome,
          'hoje' => Time.now.strftime('%Y-%m-%d'), 'agora' => Time.now.to_i, 'ocioso' => ocioso,
          'etapa' => model ? calcular_etapa(model) : nil, 'cena' => model ? cena_de(model) : '',
          'trechos' => d['trechos'].select { |dia, _| dia >= limite }, 'paradas' => d['paradas'].select { |dia, _| dia >= limite },
          'projetos' => d['projetos'], 'pessoa' => pessoa, 'resumo_ao_abrir' => resumo_ao_abrir?,
          'arquivo_dados' => arquivo_dados
        }
      end

      # prazos de entrega e horas previstas de um projeto (pasta)
      def salvar_prazos(pasta, dados)
        return false if pasta.to_s.empty? || !dados.is_a?(Hash)
        gravar
        d = ler
        d['projetos'][pasta.to_s] = dados
        escrever(d)
        true
      rescue StandardError
        false
      end

      # ao abrir um arquivo que já tem horas: o resumo do projeto, uma vez por arquivo
      def resumo_ao_abrir(model)
        return unless resumo_ao_abrir?
        caminho = model.path.to_s
        return if caminho.empty?
        @resumos ||= {}
        return if @resumos[caminho]
        @resumos[caminho] = true
        tid = UI.start_timer(1.5, false) do
          UI.stop_timer(tid)
          abrir_resumo if Sketchup.active_model && Sketchup.active_model.path.to_s == caminho && tem_horas?(caminho)
        end
      rescue StandardError
        nil
      end

      def tem_horas?(caminho)
        _n, pasta = projeto_de(caminho)
        ler['arquivos'].any? { |_k, a| a['pasta'] == pasta && a['dias'].is_a?(Hash) && a['dias'].values.sum { |et| et.values.sum(&:to_f) } >= 60 }
      end

      def abrir_resumo
        return if @dlg && @dlg.visible?
        @resumo.close if @resumo && @resumo.visible?
        r = UI::HtmlDialog.new(dialog_title: 'planê.mob · resumo do projeto', preferences_key: 'ArqLais_Marce_HorasResumo', scrollable: true, resizable: true,
                               width: 520, height: 470, min_width: 400, min_height: 360, style: UI::HtmlDialog::STYLE_DIALOG)
        r.set_file(File.join(PASTA_UI, 'horas.html'))
        envia = -> { r.execute_script("Horas.receber(#{Util.json(estado.merge('modo' => 'resumo'))})") }
        r.add_action_callback('pronto') { |_c, _j| envia.call }
        r.add_action_callback('estado') { |_c, _j| envia.call }
        r.add_action_callback('completo') { |_c, _j| fechar_depois(r); abrir }
        r.add_action_callback('fechar') { |_c, _j| fechar_depois(r) }
        r.add_action_callback('resumo') do |_c, j|
          Sketchup.write_default(PREF, 'resumo', (Util.ler_json(j) || {})['ligado'] ? true : false)
          envia.call
        end
        r.set_on_closed { @resumo = nil if @resumo.equal?(r) }
        @resumo = r
        r.show
      end

      def fechar_depois(dlg)
        tid = UI.start_timer(0, false) do
          UI.stop_timer(tid)
          dlg.close
        end
      end

      def abrir
        @resumo.close if @resumo && @resumo.visible?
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
        d.add_action_callback('planilha') { |_c, j| salvar_planilha(Util.ler_json(j) || {}) }
        d.add_action_callback('prazos') do |_c, j|
          o = Util.ler_json(j) || {}
          salvar_prazos(o['pasta'], o['dados'])
          envia.call
        end
        d.add_action_callback('pessoa') do |_c, j|
          Sketchup.write_default(PREF, 'pessoa', (Util.ler_json(j) || {})['nome'].to_s.strip[0, 40])
          envia.call
        end
        d.add_action_callback('resumo') do |_c, j|
          Sketchup.write_default(PREF, 'resumo', (Util.ler_json(j) || {})['ligado'] ? true : false)
          envia.call
        end
        d.set_on_closed { @dlg = nil if @dlg.equal?(d) }
        @dlg = d
        d.show
      end

      def pasta_relatorios
        dir = File.join(Util.pasta_usuario, 'relatorios')
        Dir.mkdir(dir) unless File.directory?(dir)
        dir
      end

      # o PDF é o mesmo relatório, que já abre pedindo para imprimir (escolha "Salvar como PDF")
      def salvar_relatorio(o)
        nome = Util.nome_arquivo("horas - #{o['projeto']} - #{Time.now.strftime('%Y-%m-%d')}#{o['pdf'] ? ' - pdf' : ''}")
        caminho = File.join(pasta_relatorios, nome + '.html')
        File.open(caminho, 'wb') { |f| f.write(o['html'].to_s) }
        UI.openURL('file:///' + caminho.tr('\\', '/'))
        caminho
      rescue StandardError => e
        UI.messagebox("Não deu para salvar o relatório: #{e.message}")
        nil
      end

      # planilha: CSV com ; (o Excel em português abre direto, com acento)
      def salvar_planilha(o)
        nome = Util.nome_arquivo("horas - #{o['nome']} - #{Time.now.strftime('%Y-%m-%d')}")
        caminho = File.join(pasta_relatorios, nome + '.csv')
        File.open(caminho, 'wb') { |f| f.write("\uFEFF" + o['csv'].to_s.gsub(/\r?\n/, "\r\n")) }
        UI.openURL('file:///' + caminho.tr('\\', '/'))
        caminho
      rescue StandardError => e
        UI.messagebox("Não deu para salvar a planilha: #{e.message}")
        nil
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
