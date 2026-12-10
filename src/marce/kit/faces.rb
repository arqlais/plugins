# planê.mob · ferramentas — faces e peso do modelo:
# vira para fora as faces de costas (azuis), passa a pintura do verso para a frente, analisa o
# que deixa o arquivo pesado, limpa o que não é usado e troca componentes pesados por caixas
# enquanto você modela (e volta os originais antes do render).
module ArqLais
  module Marce
    module Kit
      module Faces
        B = Base

        module_function

        def handle(acao, p)
          case acao
          when 'fix_faces' then corrigir_faces(p)
          when 'scan' then analisar
          when 'clean' then limpar(p)
          when 'heavy' then pesados
          when 'select_heavy' then selecionar_pesado(p)
          when 'proxy' then trocar_por_caixa(p)
          when 'unproxy' then voltar_originais
          else B.erro('Ação desconhecida.')
          end
        end

        # os móveis da planê.mob e os rodapés têm a sua própria edição: ficam de fora da troca por caixa
        def nosso?(e)
          !e.get_attribute(DICT, 'spec').nil? || !e.get_attribute(DICT, 'rodape').nil?
        end

        # ---------------------------------------------------------- faces invertidas
        def corrigir_faces(p)
          sel = B.selecao.to_a
          escopo = sel.empty? ? B.model.active_entities.to_a : sel
          st = Hash.new(0)
          B.operacao('planê.mob · corrigir faces') do
            vistas = {}
            colecoes(escopo, vistas).each { |faces| corrigir(faces, p, st) }
          end
          msg = st[:viradas].zero? && st[:pintura].zero? ? 'Todas as faces já estavam viradas para fora.' : 'Faces corrigidas. Um Ctrl+Z desfaz.'
          B.ok(msg, 'stats' => [['faces lidas', B.br(st[:faces], 0)], ['faces viradas', B.br(st[:viradas], 0)],
                                ['pinturas passadas para a frente', B.br(st[:pintura], 0)]])
        end

        # faces por coleção (cada grupo/componente é tratado uma vez)
        def colecoes(itens, vistas)
          out = []
          soltas = itens.grep(Sketchup::Face)
          out << soltas unless soltas.empty?
          itens.select { |e| B.instancia?(e) }.each do |inst|
            d = inst.definition
            next if vistas[d]
            vistas[d] = true
            ents = B.entidades_de(inst).to_a
            fs = ents.grep(Sketchup::Face)
            out << fs unless fs.empty?
            out.concat(colecoes(ents.select { |e| B.instancia?(e) }, vistas))
          end
          out
        end

        def corrigir(faces, p, st)
          st[:faces] += faces.size
          if B.lig?(p['pintura'], true)
            faces.each do |f|
              next unless f.back_material && !f.material
              f.material = f.back_material
              f.back_material = nil
              st[:pintura] += 1
            end
          end
          conj = {}
          faces.each { |f| conj[f] = true }
          feitas = {}
          faces.each do |f0|
            next if feitas[f0]
            comp = mesmo_sentido(f0, conj, feitas, st)
            para_fora(comp, st)
          end
        end

        # faces ligadas ficam com o mesmo sentido (cada aresta percorrida ao contrário pelas duas)
        def mesmo_sentido(f0, conj, feitas, st)
          comp = [f0]
          feitas[f0] = true
          fila = [f0]
          until fila.empty?
            f = fila.shift
            f.edges.each do |e|
              e.faces.each do |g|
                next if g == f || feitas[g] || !conj[g]
                if e.reversed_in?(g) == e.reversed_in?(f)
                  g.reverse!
                  st[:viradas] += 1
                end
                feitas[g] = true
                comp << g
                fila << g
              end
            end
          end
          comp
        end

        # vira o conjunto todo se estiver olhando para dentro
        def para_fora(comp, st)
          dentro = {}
          comp.each { |f| dentro[f] = true }
          fechado = comp.all? { |f| f.edges.all? { |e| e.faces.count { |g| dentro[g] } == 2 } }
          if fechado
            vol = comp.sum do |f|
              q = f.vertices[0].position
              n = f.normal
              f.area * (q.x * n.x + q.y * n.y + q.z * n.z)
            end
            virar = vol < 0
          else
            c = Geom::BoundingBox.new.add(comp.flat_map { |f| f.vertices.map(&:position) }).center
            nota = comp.sum { |f| f.area * f.normal.dot(c.vector_to(f.bounds.center)) }
            # superfície plana (piso solto): a frente fica para cima
            nota = comp.sum { |f| f.area * f.normal.z } if nota.abs < 1e-6 * comp.sum(&:area)
            virar = nota < 0
          end
          return unless virar
          comp.each(&:reverse!)
          st[:viradas] += comp.size
        end

        # ---------------------------------------------------------- peso do modelo
        def analisar
          m = B.model
          s = Hash.new(0)
          prof = 0
          mats = {}
          andar = lambda do |ents, d|
            prof = d if d > prof
            ents.each do |e|
              case e
              when Sketchup::Face
                s[:faces] += 1
                mats[e.material] = true if e.material
                mats[e.back_material] = true if e.back_material
                s[:verso] += 1 if e.material.nil? && e.back_material
              when Sketchup::Edge
                s[:arestas] += 1
                s[:mini] += 1 if e.length < 0.04
              end
              s[:ocultos] += 1 if e.respond_to?(:hidden?) && e.hidden?
              if B.instancia?(e)
                mats[e.material] = true if e.material
                andar.call(B.entidades_de(e), d + 1)
              end
            end
          end
          andar.call(m.entities, 0)
          s[:soltas] = m.entities.grep(Sketchup::Edge).count { |e| e.faces.empty? }
          defs_sem_uso = m.definitions.count { |d| !d.image? && d.instances.empty? && !d.group? }
          mats_sem_uso = m.materials.count { |mt| !mats[mt] }
          tam = m.path.to_s.empty? ? 0 : (File.size(m.path) rescue 0)
          # [rótulo, valor, ok? (nil = só informação)]
          stats = [
            ['faces', B.br(s[:faces], 0), nil], ['arestas', B.br(s[:arestas], 0), nil],
            ['componentes sem uso', defs_sem_uso.to_s, defs_sem_uso.zero?],
            ['materiais sem uso', mats_sem_uso.to_s, mats_sem_uso.zero?],
            ['linhas soltas (fora de grupo)', s[:soltas].to_s, s[:soltas].zero?],
            ['faces pintadas só no verso', s[:verso].to_s, s[:verso].zero?],
            ['arestas minúsculas (< 1 mm)', s[:mini].to_s, s[:mini] < 20],
            ['itens ocultos', s[:ocultos].to_s, nil],
            ['grupos dentro de grupos', "#{prof} níveis", prof < 8]
          ]
          stats << ['tamanho do arquivo', "#{B.br(tam / 1_048_576.0, 1)} MB", tam < 80 * 1_048_576] if tam > 0
          atencao = stats.count { |r| r[2] == false }
          B.ok(atencao.zero? ? 'Modelo em ordem: nada pedindo atenção.' : "#{atencao} ponto(s) de atenção, marcados em rosa.",
               'stats' => stats, 'saude' => true)
        end

        def limpar(p)
          feito = []
          B.operacao('planê.mob · limpar o modelo') do
            feito << purgar if B.lig?(p['purge'], true)
            feito << soltas if B.lig?(p['loose'])
            feito << verso if B.lig?(p['back'], true)
            feito << minusculas if B.lig?(p['tiny'])
          end
          res = analisar
          msg = feito.compact.join(' · ')
          res['msg'] = msg.empty? ? 'Nada marcado para limpar.' : "#{msg}. Um Ctrl+Z desfaz."
          res
        end

        def purgar
          m = B.model
          antes = m.definitions.size + m.materials.size + m.layers.size
          m.definitions.purge_unused
          m.materials.purge_unused
          m.layers.purge_unused
          m.styles.purge_unused if m.respond_to?(:styles) && m.styles.respond_to?(:purge_unused)
          depois = m.definitions.size + m.materials.size + m.layers.size
          "#{antes - depois} itens sem uso removidos"
        end

        def soltas
          es = B.model.entities.grep(Sketchup::Edge).select { |e| e.faces.empty? }
          B.model.entities.erase_entities(es) unless es.empty?
          "#{es.size} linhas soltas apagadas"
        end

        def verso
          n = 0
          passar = lambda do |ents|
            ents.grep(Sketchup::Face).each do |f|
              next unless f.material.nil? && f.back_material
              f.material = f.back_material
              n += 1
            end
          end
          passar.call(B.model.entities)
          B.model.definitions.each { |d| passar.call(d.entities) unless d.image? }
          "#{n} faces com a pintura passada para a frente"
        end

        def minusculas
          n = 0
          B.model.definitions.each do |d|
            next if d.image?
            es = d.entities.grep(Sketchup::Edge).select { |e| e.length < 0.04 && e.faces.empty? }
            n += es.size
            d.entities.erase_entities(es) unless es.empty?
          end
          "#{n} arestas minúsculas soltas apagadas"
        end

        # ---------------------------------------------------------- o que mais pesa
        def pesados
          memo = {}
          contar = lambda do |d|
            memo[d] ||= begin
              memo[d] = 0
              d.entities.grep(Sketchup::Face).size +
                d.entities.to_a.select { |e| B.instancia?(e) }.sum { |i| contar.call(i.definition) }
            end
          end
          linhas = B.model.definitions.reject { |d| d.image? || d.instances.empty? || d.get_attribute(DICT, 'proxy_of') }.map do |d|
            f = contar.call(d)
            [d.name, f, d.instances.size, f * d.instances.size, d.group?]
          end
          linhas.sort_by! { |r| -r[3] }
          total = B.model.entities.grep(Sketchup::Face).size + B.model.entities.to_a.select { |e| B.instancia?(e) }.sum { |i| contar.call(i.definition) }
          grandes = B.model.materials.count { |mt| mt.texture && [mt.texture.image_width, mt.texture.image_height].max > 2048 }
          topo = linhas.reject { |r| r[4] }.first(12)
          B.ok(topo.empty? ? 'Nenhum componente no modelo.' : 'Os que mais pesam estão em cima. Selecione e troque por caixa enquanto modela.',
               'stats' => [['faces no modelo', B.br(total, 0), nil], ['componentes', linhas.count { |r| !r[4] }.to_s, nil],
                           ['texturas maiores que 2K', grandes.to_s, grandes < 6]],
               'pesados' => topo.map { |n, f, c, t, _g| [n, f, c, total > 0 ? (100.0 * t / total).round(1) : 0] })
        end

        def selecionar_pesado(p)
          d = B.model.definitions[p['def'].to_s]
          return B.erro('Componente não encontrado.') unless d
          ins = d.instances.select { |i| i.parent == B.model.active_entities.parent || i.parent.is_a?(Sketchup::Model) }
          ins = d.instances if ins.empty?
          B.selecao.clear
          B.selecao.add(ins)
          B.ok("#{ins.size} cópia(s) de \"#{d.name}\" selecionada(s).")
        end

        # troca os componentes selecionados (todas as cópias) por uma caixa leve do mesmo tamanho
        def trocar_por_caixa(p)
          sel = B.selecao.to_a.select { |e| B.instancia?(e) }
          pulados = sel.count { |e| nosso?(e) }
          sel = sel.reject { |e| nosso?(e) }
          return B.erro(pulados > 0 ? 'Móveis e rodapés da planê.mob não viram caixa (eles já são leves). Selecione árvores, sofás, carros…' : 'Selecione os componentes pesados (árvores, sofás, carros…).') if sel.empty?
          todas = B.lig?(p['todas'], true)
          n = 0
          menos = 0
          B.operacao('planê.mob · trocar por caixa') do
            mat = B.material('planê.mob · caixa', 'D6B3AB', 0.45)
            sel.each do |i|
              i = i.to_component if i.is_a?(Sketchup::Group) && i.respond_to?(:to_component)
              next unless i.respond_to?(:definition=)
              d = i.definition
              next if d.get_attribute(DICT, 'proxy_of')
              alvos = todas ? d.instances.to_a : [i] # antes de criar a caixa (ela guarda uma cópia do original)
              cx = caixa_para(d, mat)
              alvos.each do |t|
                t.definition = cx
                n += 1
              end
              menos += d.entities.grep(Sketchup::Face).size * alvos.size
            end
          end
          return B.erro('Nada para trocar (só componentes e grupos).') if n.zero?
          B.ok("#{n} cópia(s) viraram caixa. Antes do render, clique em \"voltar os originais\".",
               'stats' => [['trocadas', n.to_s, nil], ['faces a menos na tela', B.br(menos, 0), nil]])
        end

        # caixa do tamanho do componente; guarda o original escondido dentro dela (não some ao limpar)
        def caixa_para(d, mat)
          nome = "planê.mob caixa · #{d.name}"
          cx = B.model.definitions[nome]
          return cx if cx && cx.get_attribute(DICT, 'proxy_of')
          cx = B.model.definitions.add(nome)
          b = d.bounds
          x0, y0, z0 = b.min.x, b.min.y, b.min.z
          x1, y1, z1 = b.max.x, b.max.y, b.max.z
          z1 = z0 + 0.1 if (z1 - z0).abs < 1e-3
          f = cx.entities.add_face([x0, y0, z0], [x1, y0, z0], [x1, y1, z0], [x0, y1, z0])
          if f
            f.reverse! if f.normal.z > 0
            f.pushpull(-(z1 - z0))
          end
          cx.entities.grep(Sketchup::Face).each { |x| x.material = mat }
          guarda = cx.entities.add_instance(d, Geom::Transformation.new)
          guarda.hidden = true
          cx.set_attribute(DICT, 'proxy_of', d.name)
          cx
        end

        def voltar_originais
          n = 0
          sai = []
          B.operacao('planê.mob · voltar os originais') do
            B.model.definitions.to_a.each do |cx|
              next unless cx.get_attribute(DICT, 'proxy_of')
              guarda = cx.entities.to_a.find { |e| e.respond_to?(:definition) && e.hidden? }
              next unless guarda
              cx.instances.each do |i|
                i.definition = guarda.definition
                n += 1
              end
              sai << cx
            end
            sai.each { |cx| B.model.definitions.remove(cx) if B.model.definitions.respond_to?(:remove) }
          end
          return B.erro('Não há caixas no modelo.') if n.zero?
          B.ok("#{n} cópia(s) voltaram ao original. Pronto para o render.")
        end
      end
    end
  end
end
