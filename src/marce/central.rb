# planê.mob — central: todas as funções num lugar só, com ilustração, para que serve e como usar.
# A central só chama as funções que já existem (as mesmas dos menus e da barra); nada de lógica nova aqui.
module ArqLais
  module Marce
    module Central
      # id da janela → o que roda (exatamente o mesmo comando do menu)
      ACOES = {
        'novo' => -> { Marce.cmd_marcenaria },
        'editar' => -> { Marce.cmd_editar },
        'abrir_fechar' => -> { Marce.cmd_abrir_fechar },
        'abrir_tudo' => -> { Marce.cmd_tudo(true) },
        'fechar_tudo' => -> { Marce.cmd_tudo(false) },
        'relatorio' => -> { Marce.cmd_relatorio },
        'prancha' => -> { Marce.cmd_atualizar_prancha },
        'lista' => -> { Marce.cmd_lista_projeto },
        'biblioteca' => -> { Marce.cmd_marcenaria },
        'regras' => -> { Biblioteca.editar_regras },
        'detalhar' => -> { Detalhar.abrir },
        'cenas' => -> { Detalhar.cmd_cenas },
        'cotas' => -> { Detalhar.cmd_cotas },
        'pranchas_layout' => -> { Detalhar.cmd_pranchas },
        'inverter' => -> { Detalhar.cmd_inverter },
        'rodape' => -> { Rodape.abrir },
        'ripado' => -> { Ferramentas.abrir('ripado') },
        'forro' => -> { Ferramentas.abrir('forro') },
        'revestimento' => -> { Ferramentas.abrir('revestimento') },
        'grade' => -> { Ferramentas.abrir('grade') },
        'furo' => -> { Recorte.executar },
        'faces' => -> { Ferramentas.abrir('faces') },
        'nome' => -> { Ferramentas.abrir('nome') },
        'acervo' => -> { Ferramentas.abrir('acervo') },
        'horas' => -> { Horas.abrir },
        'autoteste' => -> { Autoteste.abrir },
        'atualizar' => -> { Atualizar.botao },
        'sobre' => -> { Marce.cmd_sobre }
      }.freeze

      module_function

      def abrir
        if @dlg && @dlg.visible?
          @dlg.bring_to_front
          return
        end
        @dlg = UI::HtmlDialog.new(dialog_title: 'planê.mob · central', preferences_key: 'ArqLais_Marce_Central', scrollable: true, resizable: true,
                                  width: 440, height: 820, min_width: 380, min_height: 480, style: UI::HtmlDialog::STYLE_UTILITY)
        @dlg.set_file(File.join(PASTA_UI, 'central.html'))
        @dlg.add_action_callback('pronto') do |_c, _j|
          @dlg.execute_script("centralVersao(#{Util.json(VERSAO)})")
          # a central é a porta de entrada: procura versão nova aqui
          tid = UI.start_timer(1, false) do
            UI.stop_timer(tid)
            begin
              # toda vez que a central abre (sem o limite de uma vez por dia): é por aqui que a versão nova chega
              Atualizar.verificar do |info, _erro|
                Aviso.disponivel(info) if info && info['nova']
              end
            rescue StandardError
              nil
            end
          end
        end
        @dlg.add_action_callback('acao') { |_c, j| executar((Util.ler_json(j) || {})['id'].to_s) }
        @dlg.show
      end

      # roda fora do clique da janela (um instante depois): janelas de aviso e ferramentas de clique
      # abrem sem disputar com a janela da central
      def executar(id)
        acao = ACOES[id]
        return unless acao
        tid = UI.start_timer(0, false) do
          UI.stop_timer(tid)
          begin
            acao.call
          rescue StandardError => e
            UI.messagebox("planê.mob: não deu para abrir (#{e.message}).")
          end
        end
      end
    end
  end
end
