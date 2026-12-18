# planê.mob — janela "ferramentas" (fora da marcenaria): ripado, forro e tabica, revestimento,
# copiar em grade, faces e peso do modelo o nome em letras de feltro e o acervo
# de decoração. Uma janela só; cada ferramenta tem o seu formulário.
#
# JS -> Ruby : sketchup.acao(JSON {req, ferr, acao, p}) · sketchup.pronto()
# Ruby -> JS : Kit.resposta(req, res) · Kit.resultado(ferr, res) (depois de um clique no modelo)
#              Kit.selecao(info) (a seleção mudou) · Kit.abrir(ferr)
module ArqLais
  module Marce
    %w[base ripado forro faces revestimento grade nome acervo].each { |f| require File.join(PASTA, 'kit', f) }

    module Ferramentas
      LISTA = {
        'ripado' => Kit::Ripado, 'forro' => Kit::Forro, 'revestimento' => Kit::Revestimento,
        'grade' => Kit::Grade, 'faces' => Kit::Faces, 'nome' => Kit::Nome, 'acervo' => Kit::Acervo
      }.freeze
      @dlg = nil unless instance_variable_defined?(:@dlg)

      module_function

      def abrir(ferr = nil)
        ferr = ferr.to_s
        ferr = nil unless LISTA.key?(ferr)
        if @dlg && @dlg.visible?
          @dlg.bring_to_front
          @dlg.execute_script("Kit.abrir(#{Util.json(ferr)})") if ferr
          avisar_selecao
          return
        end
        @inicial = ferr
        @dlg = UI::HtmlDialog.new(dialog_title: 'planê.mob · ferramentas', preferences_key: 'ArqLais_Marce_Ferramentas', scrollable: true,
                                  resizable: true, width: 420, height: 860, min_width: 380, min_height: 520, style: UI::HtmlDialog::STYLE_UTILITY)
        @dlg.set_file(File.join(PASTA_UI, 'ferramentas.html'))
        @dlg.add_action_callback('pronto') do |_c, _j|
          @dlg.execute_script("Kit.abrir(#{Util.json(@inicial)})") if @inicial
          avisar_selecao
        end
        @dlg.add_action_callback('acao') do |_c, j|
          d = Util.ler_json(j)
          res = executar(d['ferr'].to_s, d['acao'].to_s, d['p'].is_a?(Hash) ? d['p'] : {})
          @dlg.execute_script("Kit.resposta(#{Util.json(d['req'])}, #{Util.json(res)})") if @dlg
        end
        Kit.ouvinte = lambda do |f, res|
          next unless @dlg && @dlg.visible?
          @dlg.execute_script("Kit.resultado(#{Util.json(f)}, #{Util.json(res)})")
          avisar_selecao
        end
        modelo = Sketchup.active_model
        @obs ||= Observador.new
        begin
          modelo.selection.add_observer(@obs)
        rescue StandardError
          nil
        end
        @dlg.set_on_closed do
          begin
            modelo.selection.remove_observer(@obs)
          rescue StandardError
            nil
          end
        end
        @dlg.show
      end

      # roda a ação; qualquer erro vira uma mensagem na janela (nada fica pela metade: as
      # ferramentas desenham dentro de uma operação que é desfeita se der erro)
      def executar(ferr, acao, p)
        mod = LISTA[ferr]
        return { 'ok' => false, 'msg' => 'Ferramenta desconhecida.' } unless mod
        r = mod.handle(acao, p)
        r.is_a?(Hash) ? r : { 'ok' => true, 'msg' => '' }
      rescue StandardError => e
        puts "planê.mob ferramentas #{ferr}/#{acao}: #{e.class}: #{e.message}\n#{Array(e.backtrace).first(4).join("\n")}"
        { 'ok' => false, 'msg' => "Não foi possível: #{e.message}" }
      end

      # resumo leve da seleção (sem calcular áreas: a janela pede o que precisar)
      def resumo_selecao(model)
        sel = model.selection
        n = sel.length
        return { 'n' => n } if n > 400
        {
          'n' => n,
          'faces' => sel.grep(Sketchup::Face).length,
          'arestas' => sel.grep(Sketchup::Edge).length,
          'objetos' => sel.count { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) },
          'paginacao' => !Kit::Revestimento.grupo_paginacao(sel.to_a).nil?,
          'nome' => !Kit::Nome.selecionado(sel.to_a).nil?
        }
      end

      def avisar_selecao
        return unless @dlg && @dlg.visible?
        @dlg.execute_script("Kit.selecao(#{Util.json(resumo_selecao(Sketchup.active_model))})")
      rescue StandardError
        nil
      end

      # só avisa a janela (não mexe no modelo)
      class Observador < (defined?(Sketchup::SelectionObserver) ? Sketchup::SelectionObserver : Object)
        def onSelectionBulkChange(_s); Ferramentas.avisar_selecao; end
        def onSelectionCleared(_s); Ferramentas.avisar_selecao; end
        def onSelectionAdded(_s, _e); Ferramentas.avisar_selecao; end
        def onSelectionRemoved(_s, _e); Ferramentas.avisar_selecao; end
      end
    end
  end
end
