# planê.mob · decoração — acervo: objetos de decoração guardados para usar em qualquer projeto.
# Selecione o que quer guardar (um quadro, um vaso, o nome de feltro, uma mesa posta…): ele vira
# um .skp com miniatura na pasta da planê.mob, com categoria, estilo e medidas. Depois é só
# escolher no acervo e clicar no modelo. Os usados por último aparecem em "usados por último".
#
# Pasta: %APPDATA%\marce\acervo (fichas.json + <id>.skp + <id>.png). Nada vai para a internet.
require 'json'
require 'time'
require 'fileutils'

module ArqLais
  module Marce
    module Kit
      module Acervo
        B = Base
        CATEGORIAS = [
          %w[parede parede], %w[quadros quadros], %w[objetos objetos], %w[piso piso], %w[tapetes tapetes],
          ['luminarias', 'luminárias'], ['texteis', 'têxteis'], ['mesas', 'mesas e pufes']
        ].freeze
        ESTILOS = %w[minimalista maximalista].freeze
        MAX_SELECAO = 50

        module_function

        def handle(acao, p)
          case acao
          when 'list' then B.ok('', 'acervo' => para_janela)
          when 'save' then guardar(p)
          when 'place' then colocar(p['item'].to_s)
          when 'remove' then remover(p['item'].to_s)
          when 'folder'
            UI.openURL("file:///#{pasta.tr('\\', '/')}")
            B.ok('Pasta do acervo aberta.')
          else B.erro('Ação desconhecida.')
          end
        end

        # ---- arquivos ----
        def pasta
          dir = File.join(Util.pasta_usuario, 'acervo')
          FileUtils.mkdir_p(dir)
          dir
        end

        def arquivo_fichas
          File.join(pasta, 'fichas.json')
        end

        def itens
          return [] unless File.exist?(arquivo_fichas)
          lista = JSON.parse(File.read(arquivo_fichas, encoding: 'UTF-8'))
          lista.is_a?(Array) ? lista.select { |i| i.is_a?(Hash) && i['id'] } : []
        rescue JSON::ParserError, SystemCallError
          []
        end

        def gravar(lista)
          tmp = arquivo_fichas + '.tmp'
          File.open(tmp, 'w:UTF-8') { |f| f.write(JSON.pretty_generate(lista)) }
          File.rename(tmp, arquivo_fichas)
        end

        def caminho(fi, ext = 'skp')
          File.join(pasta, "#{fi['id']}.#{ext}")
        end

        def categoria(c)
          CATEGORIAS.any? { |k, _| k == c.to_s } ? c.to_s : 'objetos'
        end

        # o que a janela mostra: os mais novos primeiro (a janela ordena por uso quando pedido)
        def para_janela
          itens.select { |fi| File.exist?(caminho(fi)) }.map do |fi|
            png = caminho(fi, 'png')
            fi.merge('miniatura' => File.exist?(png) ? png.tr('\\', '/') : nil)
          end.each_with_index.sort_by { |fi, i| [fi['criado'].to_s, i] }.reverse.map(&:first) # no mesmo segundo, o último guardado vem antes
        end

        def novo_id
          "d#{Time.now.strftime('%Y%m%d%H%M%S')}#{rand(1000).to_s.rjust(3, '0')}"
        end

        # ---- guardar ----
        def selecionados
          B.selecao.to_a.select { |e| B.instancia?(e) }
        end

        def nome_sugerido(insts)
          i = insts.first
          n = i.name.to_s.strip
          n = i.definition.name.to_s.strip if n.empty? && !i.is_a?(Sketchup::Group)
          n = n.sub(/\ANome · /, 'Nome ')
          n.empty? || n =~ /\AGrupo#?\d*\z/ ? 'objeto de decoração' : n
        end

        def guardar(p)
          insts = selecionados
          return B.erro('Selecione o objeto (grupo ou componente) que vai para o acervo. Linhas e faces soltas: faça um grupo antes.') if insts.empty?
          return B.erro("Selecione no máximo #{MAX_SELECAO} objetos de uma vez.") if insts.size > MAX_SELECAO
          nome = p['novo_nome'].to_s.gsub(/[\r\n\t]+/, ' ').strip[0, 60]
          nome = nome_sugerido(insts) if nome.empty?
          fi = { 'id' => novo_id, 'nome' => nome, 'categoria' => categoria(p['categoria']),
                 'estilo' => ESTILOS.include?(p['estilo'].to_s) ? p['estilo'].to_s : '', 'criado' => Time.now.iso8601, 'usos' => 0 }
          caixa = Geom::BoundingBox.new
          insts.each { |i| caixa.add(i.bounds.min, i.bounds.max) }
          fi['medidas'] = [caixa.width, caixa.height, caixa.depth].map { |v| B.to_cm(v).round(1) }
          salvar_arquivo(insts, caixa, caminho(fi), caminho(fi, 'png'))
          raise 'o arquivo não foi gravado' unless File.size?(caminho(fi))
          gravar(itens + [fi])
          B.ok("\"#{nome}\" guardado no acervo (#{CATEGORIAS.to_h[fi['categoria']]}). Abra em qualquer projeto e coloque com um clique.",
               'acervo' => para_janela, 'valores' => { 'novo_nome' => '' })
        rescue StandardError => e
          [caminho(fi), caminho(fi, 'png')].each { |f| File.delete(f) if f && File.exist?(f) } if fi
          B.erro("Não deu para guardar: #{e.message}")
        end

        # Salva cópias dos objetos num envoltório temporário, com o meio da base na origem (ao
        # colocar, o objeto fica em pé no ponto clicado). O envoltório é desfeito no fim: o modelo
        # aberto não muda.
        def salvar_arquivo(insts, caixa, destino, miniatura)
          m = B.model
          ents = m.active_entities
          base = Geom::Point3d.new((caixa.min.x + caixa.max.x) / 2.0, (caixa.min.y + caixa.max.y) / 2.0, caixa.min.z)
          mover = Geom::Transformation.translation(base.vector_to(Geom::Point3d.new(0, 0, 0)))
          envolve = nil
          copias = []
          m.start_operation('planê.mob · guardar no acervo', true)
          begin
            copias = insts.map do |i|
              c = i.is_a?(Sketchup::Group) ? i.copy : ents.add_instance(i.definition, i.transformation)
              c.name = i.name
              c.material = i.material
              (i.attribute_dictionaries || []).each { |dic| dic.each_pair { |k, v| c.set_attribute(dic.name, k, v) } }
              c
            end
            envolve = ents.add_group(copias)
            envolve.entities.each { |e| e.transformation = mover * e.transformation if B.instancia?(e) }
            d = envolve.definition
            d.save_as(destino)
            begin
              d.save_thumbnail(miniatura) if d.respond_to?(:save_thumbnail)
            rescue StandardError
              nil # sem miniatura o objeto continua no acervo
            end
          ensure
            envolve.erase! if envolve && envolve.valid?
            copias.each { |c| c.erase! if c.valid? }
            m.abort_operation
          end
        end

        # ---- colocar ----
        def colocar(id)
          fi = itens.find { |i| i['id'] == id }
          return B.erro('Este objeto não está mais no acervo.', 'acervo' => para_janela) unless fi && File.exist?(caminho(fi))
          m = B.model
          d = m.definitions.find { |x| x.get_attribute(DICT, 'acervo').to_s == id }
          unless d
            m.start_operation('planê.mob · trazer do acervo', true)
            begin
              d = m.definitions.load(caminho(fi))
              base = "#{fi['nome']} (acervo)"
              nome = base
              k = 1
              nome = "#{base} #{k += 1}" while m.definitions[nome]
              d.name = nome
              d.set_attribute(DICT, 'acervo', id)
              m.commit_operation
            rescue StandardError => e
              m.abort_operation
              return B.erro("Não deu para abrir o objeto: #{e.message}")
            end
          end
          m.place_component(d, false)
          lista = itens
          ficha = lista.find { |i| i['id'] == id }
          ficha['usos'] = ficha['usos'].to_i + 1
          ficha['ultimo_uso'] = Time.now.iso8601
          gravar(lista)
          B.ok("Clique no modelo onde \"#{fi['nome']}\" vai ficar (a base fica no ponto). Esc cancela.", 'clicando' => true, 'acervo' => para_janela)
        end

        # ---- tirar do acervo (o que já foi colocado nos projetos continua lá) ----
        def remover(id)
          lista = itens
          fi = lista.find { |i| i['id'] == id }
          return B.erro('Este objeto não está mais no acervo.', 'acervo' => para_janela) unless fi
          [caminho(fi), caminho(fi, 'png')].each { |f| File.delete(f) if File.exist?(f) }
          gravar(lista.reject { |i| i['id'] == id })
          B.ok("\"#{fi['nome']}\" saiu do acervo. Nos projetos em que você já usou, ele continua.", 'acervo' => para_janela)
        end
      end
    end
  end
end
