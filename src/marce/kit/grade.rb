# planê.mob · ferramentas — copiar em grade (luminárias no forro, vasos na varanda) ou ao longo
# de linhas (cadeiras em volta da mesa, postes). Selecione o objeto e a face (ou as linhas).
module ArqLais
  module Marce
    module Kit
      module Grade
        B = Base
        MAX_COPIAS = 2000

        module_function

        def handle(acao, p)
          return B.erro('Ação desconhecida.') unless acao == 'build'
          sel = B.selecao.to_a
          itens = sel.select { |e| B.instancia?(e) }
          return B.erro('Selecione UM grupo ou componente (o objeto a copiar) e, se quiser, a face ou as linhas.') if itens.size != 1
          item = itens[0]
          novas = []
          B.operacao('planê.mob · copiar') do
            novas = if p['modo'].to_s == 'caminho'
                      no_caminho(item, sel.grep(Sketchup::Edge), p)
                    else
                      em_grade(item, sel.grep(Sketchup::Face).first, p)
                    end
            item.erase! if B.lig?(p['apagar']) && novas.any?
          end
          B.selecao.clear
          B.selecao.add(novas)
          B.ok("#{novas.size} cópia(s) feitas e selecionadas. Um Ctrl+Z desfaz.", 'stats' => [['cópias', novas.size.to_s]])
        rescue RuntimeError => e
          B.erro(e.message)
        end

        # quantas cabem numa medida, com margem dos dois lados (sempre pelo menos 1, no centro)
        def quantas(medida, margem, espaco)
          [((medida - 2 * margem) / espaco).floor, 0].max + 1
        end

        # posições (x, y) de uma grade centrada em (cx, cy)
        def grade_centrada(cx, cy, nx, ny, ex, ey)
          x0 = cx - (nx - 1) * ex / 2.0
          y0 = cy - (ny - 1) * ey / 2.0
          out = []
          nx.times { |i| ny.times { |j| out << [x0 + i * ex, y0 + j * ey] } }
          out
        end

        # deslocamentos a partir do objeto (sem a posição dele mesmo)
        def grade_a_partir(nx, ny, ex, ey)
          out = []
          nx.times { |i| ny.times { |j| out << [i * ex, j * ey] unless i.zero? && j.zero? } }
          out
        end

        def em_grade(item, face, p)
          ex = B.cm([B.num(p['esp_x'], 120), 1].max)
          ey = B.cm([B.num(p['esp_y'], 120), 1].max)
          pts = []
          if face
            raise 'A face precisa estar deitada (piso ou forro).' unless face.normal.z.abs > 0.98
            margem = B.cm([B.num(p['margem'], 60), 0].max)
            bb = face.bounds
            z = face.vertices[0].position.z
            nx = quantas(bb.width, margem, ex)
            ny = quantas(bb.height, margem, ey)
            raise "Ficariam #{nx * ny} cópias: aumente o espaçamento." if nx * ny > MAX_COPIAS
            grade_centrada(bb.center.x, bb.center.y, nx, ny, ex, ey).each do |x, y|
              q = Geom::Point3d.new(x, y, z)
              pts << q if [Sketchup::Face::PointInside, Sketchup::Face::PointOnEdge].include?(face.classify_point(q))
            end
            raise 'Nenhuma cópia coube na face. Diminua o espaçamento ou a margem.' if pts.empty?
            ancora = ancora_de(item, face.normal.z > 0 ? :baixo : :cima)
          else
            nx = [B.num(p['colunas'], 3).to_i, 1].max
            ny = [B.num(p['linhas'], 2).to_i, 1].max
            raise "Ficariam #{nx * ny} cópias: é demais para uma vez só." if nx * ny > MAX_COPIAS
            ancora = ancora_de(item, :baixo)
            grade_a_partir(nx, ny, ex, ey).each { |dx, dy| pts << Geom::Point3d.new(ancora.x + dx, ancora.y + dy, ancora.z) }
            raise 'Com 1 coluna e 1 linha não há o que copiar.' if pts.empty?
          end
          pts.map { |q| colocar(item, Geom::Transformation.translation(ancora.vector_to(q))) }
        end

        # ponto de referência do objeto: centro de baixo (piso) ou de cima (forro)
        def ancora_de(item, onde)
          b = item.bounds
          Geom::Point3d.new(b.center.x, b.center.y, onde == :cima ? b.max.z : b.min.z)
        end

        # distâncias ao longo do caminho onde vão as cópias
        def distancias(total, p)
          if p['por'] == 'quantidade'
            n = [B.num(p['qtd'], 5).to_i, 2].max
            return (0...n).map { |i| total * i / (n - 1).to_f }
          end
          passo = B.cm([B.num(p['espac'], 100), 1].max)
          ds = (0..(total / passo).floor).map { |i| i * passo }
          ds << total if B.lig?(p['fim'], true) && (total - ds.last) > passo * 0.25
          ds
        end

        def no_caminho(item, arestas, p)
          raise 'Selecione também as linhas do caminho.' if arestas.empty?
          cadeia = encadear(arestas)
          comps = cadeia.each_cons(2).map { |a, b| a.distance(b) }
          total = comps.sum
          raise 'Caminho muito curto.' if total < B.cm(1)
          ds = distancias(total, p)
          raise "Ficariam #{ds.size} cópias: aumente a distância." if ds.size > MAX_COPIAS
          ancora = ancora_de(item, :baixo)
          girar = B.lig?(p['girar'], true)
          ref = nil
          ds.map do |d|
            q, dir = na_distancia(cadeia, comps, d)
            t = Geom::Transformation.translation(ancora.vector_to(q))
            if girar
              ang = Math.atan2(dir.y, dir.x)
              ref ||= ang
              t = Geom::Transformation.rotation(q, Geom::Vector3d.new(0, 0, 1), ang - ref) * t
            end
            colocar(item, t)
          end
        end

        # liga as arestas selecionadas numa sequência de pontos (de uma ponta à outra)
        def encadear(arestas)
          resto = arestas.dup
          e = resto.shift
          pts = [e.start.position, e.end.position]
          until resto.empty?
            prox = resto.find { |x| x.vertices.any? { |v| v.position == pts.last } }
            if prox
              pts << (prox.start.position == pts.last ? prox.end.position : prox.start.position)
            else
              prox = resto.find { |x| x.vertices.any? { |v| v.position == pts.first } }
              break unless prox
              pts.unshift(prox.start.position == pts.first ? prox.end.position : prox.start.position)
            end
            resto.delete(prox)
          end
          pts
        end

        def na_distancia(cadeia, comps, d)
          acc = 0.0
          comps.each_with_index do |l, i|
            if d <= acc + l + 1e-6 || i == comps.size - 1
              a = cadeia[i]
              b = cadeia[i + 1]
              t = l > 0 ? [[(d - acc) / l, 0].max, 1].min : 0
              return [Geom::Point3d.new(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t), a.vector_to(b)]
            end
            acc += l
          end
        end

        def colocar(item, t)
          ents = B.model.active_entities
          if item.is_a?(Sketchup::Group)
            c = item.copy
            c.transformation = t * item.transformation
            c
          else
            c = ents.add_instance(item.definition, t * item.transformation)
            c.material = item.material
            c.layer = item.layer
            c
          end
        end
      end
    end
  end
end
