# planê.mob — menus, barra de ferramentas e menu de contexto
require 'sketchup.rb'
require 'json'

module ArqLais
  module Marce
    PASTA_UI = File.join(PASTA, 'ui').freeze unless const_defined?(:PASTA_UI, false)
    PASTA_ICONES = File.join(PASTA, 'icons').freeze unless const_defined?(:PASTA_ICONES, false)
    DICT = 'marce'.freeze unless const_defined?(:DICT, false)

    require File.join(PASTA, 'util')
    require File.join(PASTA, 'materiais')
    require File.join(PASTA, 'volume')
    require File.join(PASTA, 'biblioteca')
    require File.join(PASTA, 'construtor')
    require File.join(PASTA, 'abrir_fechar')
    require File.join(PASTA, 'exportar')
    require File.join(PASTA, 'atualizar')
    require File.join(PASTA, 'aviso')
    require File.join(PASTA, 'dialogo')
    require File.join(PASTA, 'autoteste')
    require File.join(PASTA, 'rodape')
    require File.join(PASTA, 'recorte')
    require File.join(PASTA, 'ferramentas')
    require File.join(PASTA, 'detalhar')
    require File.join(PASTA, 'central')
    require File.join(PASTA, 'horas')

    # arquivos M01/P01 gerados aqui ganham as cenas de detalhamento quando abrem (mesmo sem abrir a janela)
    Detalhar.observar
    # horas de cada projeto: conta sozinho enquanto você mexe no arquivo (só anota, não mexe no modelo)
    Horas.observar

    # sobras de versões anteriores (instaladores .rbz de 18 MB cada) saem da pasta temporária
    UI.start_timer(5, false) { Atualizar.limpar_temporarios } unless @limpou_temp
    @limpou_temp = true

    # ------------------------------------------------------------ comandos
    # Botão principal (o M): abre sempre a central com TODAS as funções, organizadas por assunto
    # (marcenaria, detalhamento, ambiente, decoração, modelo e plugin). A janela da marcenaria abre
    # quando você escolhe marcenaria lá (com um móvel selecionado, ela já abre nele para editar).
    def self.cmd_principal
      Central.abrir
    end

    # O botão M das versões antigas chama cmd_novo; depois da atualização sem reiniciar, o botão continua o
    # mesmo, então cmd_novo também abre a central (a janela da marcenaria é cmd_marcenaria)
    def self.cmd_novo
      cmd_principal
    end

    # Marcenaria: com um móvel selecionado, abre para editar; sem seleção, a janela mostra os móveis do
    # arquivo (editar ou gerar relatório) e o "móvel novo"
    def self.cmd_marcenaria
      model = Sketchup.active_model
      grupo = Util.movel_selecionado(model)
      if grupo
        Dialogo.abrir_edicao(grupo)
      else
        Dialogo.abrir_novo(model)
      end
    end

    def self.cmd_editar
      grupo = Util.movel_selecionado(Sketchup.active_model)
      if grupo
        Dialogo.abrir_edicao(grupo)
      else
        UI.messagebox('Selecione um móvel gerado pela planê.mob para editar.')
      end
    end

    def self.cmd_relatorio
      grupo = Util.movel_selecionado(Sketchup.active_model)
      if grupo
        Dialogo.abrir_edicao(grupo, relatorio: true)
      else
        UI.messagebox('Selecione um móvel gerado pela planê.mob para gerar o relatório.')
      end
    end

    def self.cmd_atualizar_prancha
      model = Sketchup.active_model
      grupo = Util.movel_selecionado(model)
      return UI.messagebox('Selecione um móvel gerado pela planê.mob.') unless grupo
      if Exportar.atualizar_prancha(model, grupo)
        Sketchup.status_text = 'planê.mob: prancha atualizada (a página aberta no navegador se redesenha sozinha)'
      else
        UI.messagebox('Este móvel ainda não tem prancha salva. Gere o relatório uma vez para ligar a prancha ao móvel; depois ela acompanha as mudanças.')
      end
    end

    def self.cmd_abrir_fechar
      Sketchup.active_model.select_tool(AbrirFechar::Ferramenta.new)
    end

    def self.cmd_tudo(abrir)
      grupo = Util.movel_selecionado(Sketchup.active_model)
      if grupo
        AbrirFechar.todos(grupo, abrir)
      else
        UI.messagebox('Selecione um móvel gerado pela planê.mob.')
      end
    end

    def self.cmd_lista_projeto
      Exportar.lista_do_projeto(Sketchup.active_model)
    end

    def self.cmd_sobre
      UI.messagebox("planê.mob #{VERSAO}\nmarcenaria paramétrica para SketchUp\n\n" \
                    "1. Modele um volume (caixa) onde vai o móvel e selecione.\n" \
                    "2. Extensões → planê.mob → Novo móvel.\n" \
                    "3. Configure e clique em Gerar armário.\n\n" \
                    "Selecione o móvel e use Editar para alterar depois.\n\n" \
                    'Para atualizar: botão "Atualizar planê.mob" (barra ou menu).')
    end

    def self.icone(nome)
      svg = File.join(PASTA_ICONES, "#{nome}.svg")
      png = File.join(PASTA_ICONES, "#{nome}.png")
      File.exist?(svg) ? svg : png
    end

    def self.comando(texto, dica, icone_nome, &bloco)
      c = UI::Command.new(texto, &bloco)
      c.tooltip = texto
      c.status_bar_text = dica
      if icone_nome
        c.small_icon = icone(icone_nome)
        c.large_icon = icone(icone_nome)
      end
      c
    end

    unless file_loaded?(__FILE__) || @menus_criados
      @menus_criados = true
      c_novo = comando('planê.mob', 'Abre a planê.mob com todas as funções organizadas; a marcenaria abre quando você escolhe ela', 'novo') { cmd_principal }
      c_marcenaria = comando('Marcenaria (móvel novo ou dos móveis do arquivo)', 'Abre a janela da marcenaria: o móvel selecionado para editar, os móveis do arquivo e um móvel novo', nil) { cmd_marcenaria }
      c_editar = comando('Editar móvel', 'Abre o móvel selecionado para editar', 'editar') { cmd_editar }
      c_abrir = comando('Abrir/fechar portas e gavetas', 'Clique numa porta, gaveta ou aramado para abrir/fechar', 'abrir') { cmd_abrir_fechar }
      c_rel = comando('Relatório executivo', 'Gera o relatório executivo do móvel selecionado', 'relatorio') { cmd_relatorio }
      c_abrir_tudo = comando('Abrir tudo', 'Abre todas as portas e gavetas do móvel selecionado', nil) { cmd_tudo(true) }
      c_fechar_tudo = comando('Fechar tudo', 'Fecha todas as portas e gavetas do móvel selecionado', nil) { cmd_tudo(false) }
      c_atualizar = comando('Atualizar planê.mob', 'Procura a versão nova no GitHub e instala sem reinstalar', 'atualizar') { Atualizar.botao }
      c_cuba = comando('Fazer furo no tampo', 'Posicione o seu bloco de cuba, torneira, cooktop ou válvula em cima da pedra, selecione e clique: faz o furo sem interseccionar faces e sem sobrar arestas', 'cuba') { Recorte.executar }
      c_rodape = comando('Rodapé de parede', 'Selecione o piso, as arestas do piso ou as paredes e escolha o perfil: o rodapé encosta na parede, do lado do ambiente', 'rodape') { Rodape.abrir }
      c_ripado = comando('Ripado na parede', 'Ripas na parede, forro, porta ou painel, com fundo e conta de barras', nil) { Ferramentas.abrir('ripado') }
      c_forro = comando('Forro e tabica', 'Forro rebaixado com tabica, cortineiro, sanca ou moldura de teto, a partir do piso do ambiente', nil) { Ferramentas.abrir('forro') }
      c_revest = comando('Revestimento (paginação de piso e parede)', 'Paginação de piso e parede: padrões, junta, texturas e estimativa de compra', nil) { Ferramentas.abrir('revestimento') }
      c_grade = comando('Copiar em grade', 'Espalha cópias numa face (luminárias no forro) ou ao longo de linhas (cadeiras, postes)', nil) { Ferramentas.abrir('grade') }
      c_faces = comando('Faces e peso do modelo', 'Vira as faces de costas para fora, mostra o que pesa e limpa o modelo', nil) { Ferramentas.abrir('faces') }
      c_detalhar = comando('Gerar arquivo do móvel (M01 / P01)', 'Separa os móveis selecionados do M00 em M01, M02… (marmoraria P01, P02…) com as cenas de vistas e cortes', 'detalhar') { Detalhar.abrir }
      c_nome = comando('Nome em letras de feltro', 'Nome personalizado na parede: letras de feltro com fonte, cor e medidas que você muda depois', nil) { Ferramentas.abrir('nome') }
      c_acervo = comando('Acervo de decoração', 'Guarde quadros, vasos, tapetes e outros objetos por categoria e coloque em qualquer projeto com um clique', nil) { Ferramentas.abrir('acervo') }
      c_lista = comando('Lista de peças do projeto (CSV)', 'Soma as peças de todos os móveis da planê.mob no modelo', nil) { cmd_lista_projeto }

      c_central = comando('Central da planê.mob', 'Todas as funções da planê.mob num lugar só, com como usar', nil) { Central.abrir }

      # Extensões › planê.mob: a central primeiro, depois as funções por assunto (os mesmos comandos de sempre)
      menu = UI.menu('Extensions').add_submenu('planê.mob')
      menu.add_item(c_central)
      menu.add_item(c_novo)
      menu.add_item(c_marcenaria)
      menu.add_separator
      m_marc = menu.add_submenu('Marcenaria')
      m_marc.add_item(c_editar)
      m_marc.add_separator
      m_marc.add_item(c_abrir)
      m_marc.add_item(c_abrir_tudo)
      m_marc.add_item(c_fechar_tudo)
      m_marc.add_separator
      m_marc.add_item(c_rel)
      m_marc.add_item('Atualizar prancha do móvel') { cmd_atualizar_prancha }
      m_marc.add_item(c_lista)
      m_marc.add_item('Regras das ferragens (dobradiças, corrediças e puxadores)') { Biblioteca.editar_regras }
      m_det = menu.add_submenu('Detalhamento')
      m_det.add_item(c_detalhar)
      m_det.add_item('Criar cenas de detalhamento (este arquivo)') { Detalhar.cmd_cenas }
      m_det.add_item('Refazer as cotas do móvel (este arquivo)') { Detalhar.cmd_cotas }
      m_det.add_item('Montar as pranchas no LayOut (este arquivo)') { Detalhar.cmd_pranchas }
      m_det.add_item('Inverter cortes') { Detalhar.cmd_inverter }
      m_amb = menu.add_submenu('Ambiente')
      m_amb.add_item(c_rodape)
      m_amb.add_item(c_ripado)
      m_amb.add_item(c_forro)
      m_amb.add_item(c_revest)
      m_amb.add_item(c_grade)
      m_amb.add_item(c_cuba)
      m_dec = menu.add_submenu('Decoração')
      m_dec.add_item(c_acervo)
      m_dec.add_item(c_nome)
      m_mod = menu.add_submenu('Modelo e plugin')
      m_mod.add_item(c_faces)
      m_mod.add_separator
      m_mod.add_item('Horas do projeto') { Horas.abrir }
      m_mod.add_item('Autoteste (confere o plugin neste SketchUp)') { Autoteste.abrir }
      m_mod.add_item(c_atualizar)
      m_mod.add_item('Sobre a planê.mob') { cmd_sobre }

      tb = UI::Toolbar.new('planê.mob')
      # o principal (colorido) abre tudo; depois os atalhos, só traço
      tb.add_item(c_novo)
      tb.add_separator
      tb.add_item(c_editar)
      tb.add_item(c_abrir)
      tb.add_item(c_rel)
      tb.add_item(c_cuba)
      tb.add_item(c_rodape)
      tb.add_item(c_detalhar)
      tb.add_separator
      tb.add_item(c_atualizar)
      tb.restore

      # a busca de atualização acontece só quando a janela da planê.mob abre (nada ao abrir o SketchUp)

      UI.add_context_menu_handler do |ctx|
        model = Sketchup.active_model
        grupo = Util.movel_selecionado(model)
        if grupo
          sub = ctx.add_submenu('planê.mob')
          sub.add_item(c_editar)
          sub.add_item(c_abrir_tudo)
          sub.add_item(c_fechar_tudo)
          sub.add_item(c_rel)
          sub.add_item(c_detalhar)
        elsif Volume.provavel?(model)
          ctx.add_submenu('planê.mob').add_item('Criar móvel neste volume') { cmd_marcenaria }
        elsif model.selection.any? { |e| Rodape.rodape?(e) }
          ctx.add_item('Editar rodapé (planê.mob)') { Rodape.abrir }
        elsif Kit::Nome.selecionado(model.selection.to_a)
          ctx.add_item('Editar nome de feltro (planê.mob)') { Ferramentas.abrir('nome') }
        elsif model.selection.any? { |e| Recorte.objeto?(e) }
          ctx.add_item(c_cuba)
        end
        ctx.add_item(c_detalhar) if !grupo && Detalhar.tem_alvo?(model)
      end

      file_loaded(__FILE__)
    end
  end
end
