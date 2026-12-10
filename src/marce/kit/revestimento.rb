# planê.mob · ferramentas — revestimento: paginação de piso e parede (ou qualquer face).
# 8 padrões, junta, espessura, ponto inicial e giro escolhidos no modelo, texturas sorteadas,
# acabamentos de pedra, estimativa ao vivo e edição de uma paginação já feita.
# O mesmo gerador de padrões está em ferramentas.html (prévia), com o mesmo sorteio (rnd).
require 'json'

module ArqLais
  module Marce
    module Kit
      module Revestimento
        B = Base
        G = Geom2
        MAX_PECAS = 15_000
        PADROES = %w[horizontal vertical diagonal tijolo damas chevron espinha organica].freeze
        ACABAMENTOS = %w[plano reto relevo chanfrado rustico].freeze
        @escolhida = nil unless instance_variable_defined?(:@escolhida)

        module_function

        # número pseudoaleatório estável (mesma entrada → mesmo valor), 0..1 (igual ao tileRnd da janela)
        def rnd(a, b, s)
          m = 0xffffffff
          x = (a * 374_761_393 + b * 668_265_263 + s * 2_147_483_647) & m
          x = ((x ^ (x >> 16)) * 0x85ebca6b) & m
          x = ((x ^ (x >> 13)) * 0xc2b2ae35) & m
          (x ^ (x >> 16)) / 4_294_967_296.0
        end

        def ret(x, y, a, b)
          { pts: [[x, y], [x + a, y], [x + a, y + b], [x, y + b]], o: [x, y], ex: [a, 0.0], ey: [0.0, b] }
        end

        # peça-base de cada padrão: vetores da repetição (t1, t2), peças da célula e giro próprio
        # w = comprimento da peça, h = largura, j = junta (polegadas)
        def celula(pad, w, h, j, p)
          sx = w + j
          sy = h + j
          case pad
          when 'vertical'
            v = { pts: ret(0, 0, h, w)[:pts], o: [h, 0.0], ex: [0.0, w], ey: [-h, 0.0] }
            { t1: [h + j, 0.0], t2: [0.0, w + j], pecas: [v], giro: 0 }
          when 'diagonal'
            { t1: [sx, 0.0], t2: [0.0, sy], pecas: [ret(0, 0, w, h)], giro: 45 }
          when 'tijolo'
            desl = p['amarr'] == 'terco' ? 1.0 / 3 : 0.5
            { t1: [sx, 0.0], t2: [sx * desl, sy], pecas: [ret(0, 0, w, h)], giro: 0 }
          when 'chevron'
            ca = Math.cos(Math::PI / 4)
            cw = w * ca
            hv = h / ca
            x0 = cw + j
            esq = { pts: [[0.0, 0.0], [cw, cw], [cw, cw + hv], [0.0, hv]], o: [0.0, 0.0], ex: [cw, cw], ey: [0.0, hv] }
            dir = { pts: [[x0, cw], [x0 + cw, 0.0], [x0 + cw, hv], [x0, cw + hv]], o: [x0, cw], ex: [cw, -cw], ey: [0.0, hv] }
            { t1: [2 * cw + 2 * j, 0.0], t2: [0.0, hv + j / ca], pecas: [esq, dir], giro: 0 }
          when 'espinha'
            hz = ret(0, 0, w, h)
            vt = { pts: ret(0, h + j, h, w)[:pts], o: [h, h + j], ex: [0.0, w], ey: [-h, 0.0] }
            { t1: [h + j, h + j], t2: [w + j, -(w + j)], pecas: [hz, vt], giro: -45 }
          else # horizontal, damas
            { t1: [sx, 0.0], t2: [0.0, sy], pecas: [ret(0, 0, w, h)], giro: 0 }
          end
        end

        # parte do polígono convexo onde dot(q, n) <= c
        def semiplano(poly, n, c)
          out = []
          poly.each_with_index do |a, i|
            b = poly[(i + 1) % poly.size]
            da = G.dot(a, n) - c
            db = G.dot(b, n) - c
            out << a if da <= 0
            if (da <= 0) != (db <= 0)
              t = da / (da - db)
              out << [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]
            end
          end
          out
        end

        # tira da peça (convexa) o que cai nos furos; devolve pedaços convexos
        def tirar_furos(poly, partes_furos)
          partes = [poly]
          partes_furos.each do |(hx0, hy0, hx1, hy1), convexos|
            convexos.each do |hc|
              partes = partes.flat_map do |pc|
                bx0, by0, bx1, by1 = G.caixa(pc)
                next [pc] if bx1 <= hx0 || bx0 >= hx1 || by1 <= hy0 || by0 >= hy1
                menos_convexo(pc, hc)
              end
            end
          end
          partes.select { |q| q.size >= 3 && G.area(q) > 1e-6 }
        end

        # peça − furo convexo (anti-horário) = pedaços fora de cada lado do furo
        def menos_convexo(pc, furo)
          out = []
          resto = pc
          furo.each_with_index do |a, i|
            b = furo[(i + 1) % furo.size]
            d = G.sub(b, a)
            nrm = [d[1], -d[0]] # aponta para fora do furo
            k = G.dot(a, nrm)
            fora = semiplano(resto, G.mul(nrm, -1), -k)
            out << fora if fora.size >= 3 && G.area(fora) > 1e-6
            resto = semiplano(resto, nrm, k)
            break if resto.size < 3
          end
          out
        end

        def convexo?(poly)
          poly.each_index.all? do |i|
            a = poly[i - 1]
            b = poly[i]
            q = poly[(i + 1) % poly.size]
            G.cross(G.sub(b, a), G.sub(q, b)) >= -1e-9
          end
        end

        # triângulos de um polígono simples anti-horário (corte de orelhas)
        def triangular(poly)
          pts = poly.dup
          tris = []
          guarda = 0
          while pts.size > 3 && guarda < 10_000
            guarda += 1
            orelha = pts.each_index.find do |i|
              a = pts[i - 1]
              b = pts[i]
              q = pts[(i + 1) % pts.size]
              next false if G.cross(G.sub(b, a), G.sub(q, b)) <= 1e-12
              pts.none? { |x| !x.equal?(a) && !x.equal?(b) && !x.equal?(q) && G.dentro?(x, [a, b, q]) }
            end
            break unless orelha
            tris << [pts[orelha - 1], pts[orelha], pts[(orelha + 1) % pts.size]]
            pts.delete_at(orelha)
          end
          tris << pts if pts.size == 3
          tris
        end

        # pedra orgânica: células de Voronoi em volta de pontos sorteados numa grade
        def pedra(a, b, w, h, j, semente)
          sitio = lambda do |i, k|
            [i * (w + j) + (rnd(i, k, 1 + semente) - 0.5) * 0.7 * w, k * (h + j) + (rnd(i, k, 2 + semente) - 0.5) * 0.7 * h]
          end
          s = sitio.call(a, b)
          r = 2.5 * [w, h].max
          cel = [[s[0] - r, s[1] - r], [s[0] + r, s[1] - r], [s[0] + r, s[1] + r], [s[0] - r, s[1] + r]]
          (-3..3).each do |di|
            (-3..3).each do |dk|
              next if di.zero? && dk.zero?
              q = sitio.call(a + di, b + dk)
              n = G.sub(q, s)
              d = G.len(n)
              next if d < 1e-9
              m = G.mul(G.add(s, q), 0.5)
              cel = semiplano(cel, n, G.dot(m, n) - j / 2.0 * d)
              break if cel.size < 3
            end
          end
          return nil if cel.size < 3
          bx0, by0, bx1, by1 = G.caixa(cel)
          { pts: cel, o: [bx0, by0], ex: [bx1 - bx0, 0.0], ey: [0.0, by1 - by0] }
        end

        # peças em 2D: {pecas: [{poly:, o:, ex:, ey:, k:, r:}], inteiras:, cortadas:, area:}
        # fora/furos: polígonos 2D da face; origem: ponto inicial 2D (ou nil); medidas em polegadas
        def paginar(fora, furos, p, origem = nil)
          pad = PADROES.include?(p['padrao'].to_s) ? p['padrao'].to_s : 'horizontal'
          w = B.cm([B.num(p['pc'], 60), 0.5].max)
          h = B.cm([B.num(p['pl'], 60), 0.5].max)
          j = B.lig?(p['seca']) ? 0.0 : B.mm([B.num(p['rej'], 2), 0].max)
          semente = B.num(p['seed'], 0).to_i
          u = celula(pad, w, h, j, p)
          ang = (B.num(p['ang'], 0) + u[:giro]) * Math::PI / 180.0
          sala = G.anti_horario(G.limpar(fora))
          c = G.centro(sala)
          rot = sala.map { |q| G.girar(q, -ang, c) }
          hrot = furos.map { |hl| hl.map { |q| G.girar(q, -ang, c) } }
          # furos (pilares, ralos) em partes convexas, para recortar as peças no formato do furo
          partes_furos = hrot.map { |hl| hl2 = G.anti_horario(G.limpar(hl)); [G.caixa(hl2), convexo?(hl2) ? [hl2] : triangular(hl2)] }
          x0, y0, x1, y1 = G.caixa(rot)
          o =
            if p['inicio'] == 'ponto' && origem
              G.girar(origem, -ang, c)
            elsif p['inicio'] == 'centro'
              cx, cy = G.centro(rot)
              [cx - w / 2.0, cy - h / 2.0]
            else
              [x0, y0]
            end
          t1 = u[:t1]
          t2 = u[:t2]
          t1, t2 = [[w + j, 0.0], [0.0, h + j]] if pad == 'organica'
          det = G.cross(t1, t2)
          ab = [[x0, y0], [x1, y0], [x1, y1], [x0, y1]].map do |q|
            d = G.sub(q, o)
            [G.cross(d, t2) / det, G.cross(t1, d) / det]
          end
          ext = u[:pecas].flat_map { |t| t[:pts] }.map { |q| G.len(q) }.max + 3 * [w, h].max
          m = (ext / [G.len(t1), G.len(t2)].min).ceil + 1
          amin = ab.map(&:first).min.floor - m
          amax = ab.map(&:first).max.ceil + m
          bmin = ab.map(&:last).min.floor - m
          bmax = ab.map(&:last).max.ceil + m
          raise 'Peças demais para esta área. Use uma peça maior ou pagine por partes.' if (amax - amin + 1) * (bmax - bmin + 1) > MAX_PECAS * 12
          pecas = []
          inteiras = 0
          cortadas = 0
          (amin..amax).each do |a|
            (bmin..bmax).each do |b|
              base = G.add(o, G.add(G.mul(t1, a), G.mul(t2, b)))
              lista = pad == 'organica' ? [pedra(a, b, w, h, j, semente)].compact : u[:pecas]
              lista.each_with_index do |t, ti|
                pts = pad == 'organica' ? t[:pts].map { |q| G.add(o, q) } : t[:pts].map { |q| G.add(base, q) }
                bx0, by0, bx1, by1 = G.caixa(pts)
                next if bx1 < x0 || bx0 > x1 || by1 < y0 || by0 > y1
                a_peca = G.area(pts)
                poly = G.recortar(rot, pts)
                next if poly.size < 3
                next if G.area(poly) < a_peca * 0.002
                partes = tirar_furos(poly, partes_furos)
                next if partes.empty?
                a2 = partes.sum { |q| G.area(q) }
                next if a2 < a_peca * 0.002
                if a2 >= a_peca * 0.995 then inteiras += 1 else cortadas += 1 end
                to = pad == 'organica' ? G.add(o, t[:o]) : G.add(base, t[:o])
                rr = rnd(a * 3 + ti, b, 9 + semente)
                partes.each do |q|
                  pecas << { poly: q.map { |x| G.girar(x, ang, c) }, o: G.girar(to, ang, c),
                             ex: G.girar(t[:ex], ang), ey: G.girar(t[:ey], ang), k: (a + b) % 2, r: rr }
                end
                raise "Peças demais (mais de #{MAX_PECAS}). Use uma peça maior ou pagine por partes." if pecas.size > MAX_PECAS
              end
            end
          end
          { pecas: pecas, inteiras: inteiras, cortadas: cortadas, area: G.area(sala) - furos.sum { |hl| G.area(hl) } }
        end

        def resumo(res, p)
          area = B.m2(res[:area])
          perda = B.num(p['perda'], 10)
          compra = area * (1 + perda / 100.0)
          caixa = B.num(p['caixa'], 0)
          stats = [['área revestida', "#{B.br(area)} m²"], ['peças inteiras', "#{res[:inteiras]} un"],
                   ['peças recortadas', "#{res[:cortadas]} un"], ['total estimado', "#{res[:inteiras] + res[:cortadas]} un"],
                   ["comprar (+#{B.br(perda, 0)}%)", "#{B.br(compra)} m²"]]
          stats << ['caixas', "#{(compra / caixa).ceil} cx de #{B.br(caixa)} m²"] if caixa > 0
          unless B.lig?(p['seca'])
            pc = B.num(p['pc'], 60) * 10
            pl = B.num(p['pl'], 60) * 10
            kg = (pc + pl) / (pc * pl) * B.num(p['esp'], 9) * B.num(p['rej'], 2) * 1.58 * area
            stats << ['rejunte', "#{B.br(kg, 1)} kg"]
          end
          stats
        end

        # ---- de onde vem a face ----
        def grupo_paginacao(sel = B.selecao.to_a)
          sel.find { |e| e.is_a?(Sketchup::Group) && e.valid? && %w[revestimento_piso revestimento_parede].include?(B.tipo_de(e).to_s) }
        end

        # [[face, transformação, paginação antiga ou nil], ...]
        def alvos
          g = grupo_paginacao
          if g
            face = begin
              B.model.find_entity_by_persistent_id(g.get_attribute(DICT, 'face_pid').to_i)
            rescue StandardError
              nil
            end
            tr = g.get_attribute(DICT, 'face_tr')
            tr = tr ? Geom::Transformation.new(tr) : B.ident
            return face && face.valid? ? [[face, tr, g]] : []
          end
          lista = B.faces_selecionadas.map { |f, t| [f, t, nil] }
          lista = [[@escolhida[0], @escolhida[1], nil]] if lista.empty? && @escolhida && @escolhida[0].valid?
          lista
        end

        def origem_2d(fr, p)
          return nil unless p['inicio'] == 'ponto' && p['ox']
          G.para_2d(Geom::Point3d.new(B.num(p['ox']), B.num(p['oy']), B.num(p['oz'])), fr)
        end

        def superficie
          t = alvos
          area = t.sum { |f, tr, _g| B.m2(G.area(G.contornos_2d(f, tr, G.referencial(f, tr))[0])) }
          { 'faces' => t.size, 'area' => B.br(area), 'editando' => !grupo_paginacao.nil? }
        end

        # ---- ações ----
        def handle(acao, p)
          case acao
          when 'surface' then B.ok('', 'superficie' => superficie)
          when 'pick'
            Sketchup.active_model.select_tool(
              Pickers::FacePicker.new('Revestimento: clique na face do piso ou da parede') do |face, tr, _pt|
                @escolhida = [face, tr]
                sel = B.selecao
                sel.clear
                sel.add(face) if face.parent.respond_to?(:entities) && face.parent.entities == B.model.active_entities
                Sketchup.active_model.select_tool(nil)
                Kit.avisar('revestimento', B.ok('Face escolhida. Ajuste e clique em fazer a paginação.', 'superficie' => superficie))
              end
            )
            B.ok('Clique na face do piso ou da parede (pode ser dentro de um grupo). Esc cancela.', 'clicando' => true)
          when 'origin'
            Sketchup.active_model.select_tool(
              Pickers::PointPicker.new('Clique onde a primeira peça começa', max: 1) do |pts|
                q = pts[0]
                Kit.avisar('revestimento', B.ok('Ponto inicial escolhido.', 'valores' => { 'inicio' => 'ponto', 'ox' => q.x.to_f, 'oy' => q.y.to_f, 'oz' => q.z.to_f }))
              end
            )
            B.ok('Clique no modelo onde a paginação começa (um canto da primeira peça).', 'clicando' => true)
          when 'rotate'
            t = alvos.first
            return B.erro('Selecione antes a face a revestir.') unless t
            Sketchup.active_model.select_tool(
              Pickers::PointPicker.new('Clique dois pontos na direção das peças', max: 2) do |pts|
                fr = G.referencial(t[0], t[1])
                a = G.para_2d(pts[0], fr)
                b = G.para_2d(pts[1], fr)
                graus = (Math.atan2(b[1] - a[1], b[0] - a[0]) * 180 / Math::PI) % 180
                graus = graus.round(1)
                Kit.avisar('revestimento', B.ok("Peças giradas em #{B.br(graus, 1)}°.", 'valores' => { 'ang' => graus }))
              end
            )
            B.ok('Clique dois pontos no modelo seguindo a direção que as peças devem ter.', 'clicando' => true)
          when 'add_image'
            arq = UI.openpanel('Imagem da peça', '', 'Imagens|*.jpg;*.jpeg;*.png||')
            return B.ok('Nenhuma imagem escolhida.') unless arq
            arq = arq.dup.force_encoding('UTF-8').tr('\\', '/')
            B.ok('Imagem adicionada.', 'valores' => { 'texturas' => (Array(p['texturas']) + [arq]).uniq })
          when 'edit'
            g = grupo_paginacao
            return B.erro('Selecione uma paginação feita pela planê.mob para editar.') unless g
            salvas = begin
              JSON.parse(g.get_attribute(DICT, 'opcoes').to_s)
            rescue StandardError
              nil
            end
            return B.erro('Esta paginação não guardou as opções.') unless salvas.is_a?(Hash)
            B.ok('Opções carregadas. Mude o que quiser e clique em atualizar a paginação.', 'valores' => salvas, 'superficie' => superficie)
          when 'estimate'
            t = alvos
            return B.ok('', 'est' => nil, 'superficie' => superficie) if t.empty?
            total = paginar_alvos(t, p).last
            B.ok('', 'est' => resumo(total, p), 'superficie' => superficie)
          when 'build' then fazer(p)
          else B.erro('Ação desconhecida.')
          end
        rescue RuntimeError => e
          B.erro(e.message)
        end

        def paginar_alvos(t, p)
          total = { inteiras: 0, cortadas: 0, area: 0.0 }
          outs = t.map do |face, tr, g|
            fr = G.referencial(face, tr)
            fora, furos = G.contornos_2d(face, tr, fr)
            res = paginar(fora, furos, p, origem_2d(fr, p))
            total[:inteiras] += res[:inteiras]
            total[:cortadas] += res[:cortadas]
            total[:area] += res[:area]
            [face, tr, g, fr, fora, res]
          end
          [outs, total]
        end

        # peça sólida: relevo (alturas variadas), chanfrado (borda inclinada) ou rústico (as duas
        # coisas + topo levemente torto, como pedra natural). Devolve a face de cima.
        def peca_pedra(e, pc, fr, esp, acab, var, chanfro, maior)
          baixo = G.anti_horario(pc[:poly])
          r1 = (pc[:r] * 7919.0) % 1.0
          r2 = (pc[:r] * 104_729.0) % 1.0
          r3 = (pc[:r] * 15_485_863.0) % 1.0
          h = esp + (acab == 'chanfrado' ? 0 : var * r1)
          topo = baixo
          if acab != 'relevo' && chanfro > 0
            t = G.deslocar(baixo, chanfro, true)
            topo = t if t.size == baixo.size && G.area_com_sinal(t) > G.area(baixo) * 0.15
          end
          c = G.centro(baixo)
          incl = acab == 'rustico' ? [(r2 - 0.5) * var / maior, (r3 - 0.5) * var / maior] : [0, 0]
          z = ->(q) { B.mm(1.5) + h + incl[0] * (q[0] - c[0]) + incl[1] * (q[1] - c[1]) }
          b3 = baixo.map { |q| G.para_3d(q, fr, B.mm(1.5)) }
          t3 = topo.map { |q| G.para_3d(q, fr, z.call(q)) }
          n = baixo.size
          n.times { |i| Sweep.quad(e, b3[i], b3[(i + 1) % n], t3[(i + 1) % n], t3[i]) }
          e.add_face(t3)
        end

        def cores
          { 'gelo' => 'EFECE6', 'areia' => 'E9E3DC', 'cimento' => 'B9B5AE', 'grafite' => '4A4F55', 'madeira' => 'B88A62' }
        end

        def hex(v, padrao)
          s = v.to_s.delete('#')
          s = cores[s] if cores.key?(s)
          s =~ /\A[0-9a-fA-F]{6}\z/ ? s.upcase : padrao
        end

        def materiais_pecas(p)
          texs = Array(p['texturas']).select { |f| File.exist?(f.to_s) }
          return texs.map { |f| material_textura(f) } unless texs.empty?
          c1 = hex(p['cor'], 'E9E3DC')
          mats = [B.material("planê.mob · peça #{c1}", c1)]
          if p['padrao'] == 'damas'
            c2 = hex(p['cor2'], '3E4B57')
            mats << B.material("planê.mob · peça #{c2}", c2)
          end
          mats
        end

        def material_textura(arq)
          nome = "planê.mob · #{File.basename(arq, '.*')}"
          mat = B.model.materials[nome] || B.model.materials.add(nome)
          mat.texture = arq unless mat.texture
          mat
        end

        def fazer(p)
          t = alvos
          return B.erro('Selecione a face do piso ou da parede (ou use "clicar na face").') if t.empty?
          acab = ACABAMENTOS.include?(p['acabamento'].to_s) ? p['acabamento'].to_s : 'plano'
          reto = acab == 'reto'
          var = B.mm(B.num(p['var'], 4))
          chanfro = B.mm(B.num(p['chanfro'], 3))
          maior = B.cm([B.num(p['pc'], 60), B.num(p['pl'], 60)].max)
          rejunte = B.lig?(p['mostrar_rej'], true)
          esp = B.mm([B.num(p['esp'], 9), 0.1].max)
          total = nil
          B.operacao('planê.mob · revestimento') do
            outs, total = paginar_alvos(t, p)
            mats = materiais_pecas(p)
            com_textura = mats.any?(&:texture)
            mat_rej = B.material("planê.mob · rejunte #{hex(p['correj'], 'BDB6AE')}", hex(p['correj'], 'BDB6AE'))
            B.selecao.clear
            outs.each do |face, tr, antigo, fr, fora, res|
              parede = !B.deitada?(face, tr)
              antigo.erase! if antigo && antigo.valid?
              grp = B.model.active_entities.add_group
              e = grp.entities
              res[:pecas].each do |pc|
                pts = pc[:poly].map { |q| G.para_3d(q, fr, B.mm(1.5)) }
                begin
                  f = %w[relevo chanfrado rustico].include?(acab) ? peca_pedra(e, pc, fr, esp, acab, var, chanfro, maior) : e.add_face(pts)
                  next unless f
                  f.reverse! if f.normal.dot(fr[:n]) < 0
                  mat = if mats.size == 1 then mats[0]
                        elsif com_textura then mats[(pc[:r] * mats.size).floor % mats.size]
                        else mats[pc[:k]]
                        end
                  if mat.texture
                    pl = f.plane # pontos no plano da própria face (peça com relevo fica mais alta)
                    a = G.para_3d(pc[:o], fr, B.mm(1.5)).project_to_plane(pl)
                    b = G.para_3d(G.add(pc[:o], pc[:ex]), fr, B.mm(1.5)).project_to_plane(pl)
                    d = G.para_3d(G.add(pc[:o], pc[:ey]), fr, B.mm(1.5)).project_to_plane(pl)
                    f.position_material(mat, [a, Geom::Point3d.new(0, 0, 1), b, Geom::Point3d.new(1, 0, 1),
                                              d, Geom::Point3d.new(0, 1, 1)], true)
                  else
                    f.material = mat
                  end
                  f.pushpull(esp) if reto
                rescue ArgumentError
                  next
                end
              end
              if rejunte
                base = e.add_group
                base.name = 'Rejunte'
                begin
                  bf = base.entities.add_face(fora.map { |q| G.para_3d(q, fr, B.mm(0.5)) })
                  if bf
                    bf.reverse! if bf.normal.dot(fr[:n]) < 0
                    bf.material = mat_rej
                    # pilares e vãos viram furos no rejunte também
                    G.contornos_2d(face, tr, fr)[1].each do |hl|
                      hf = base.entities.add_face(hl.map { |q| G.para_3d(q, fr, B.mm(0.5)) })
                      hf.erase! if hf && hf.valid?
                    end
                  end
                rescue ArgumentError
                  nil
                end
              end
              grp.name = parede ? 'Paginação de parede' : 'Paginação de piso'
              grp.layer = B.etiqueta(parede ? 'planê.mob · revestimento de parede' : 'planê.mob · piso')
              B.marcar(grp, parede ? 'revestimento_parede' : 'revestimento_piso',
                       'area_m2' => B.m2(res[:area]), 'pecas' => res[:inteiras] + res[:cortadas], 'material' => mats[0].name,
                       'opcoes' => JSON.generate(p.reject { |k, _| k == 'req' }), 'face_pid' => face.persistent_id,
                       'face_tr' => tr.to_a)
              B.selecao.add(grp)
            end
          end
          B.ok(t.any? { |x| x[2] } ? 'Paginação atualizada. Um Ctrl+Z desfaz.' : "Paginação feita em #{t.size} face(s). Um Ctrl+Z desfaz.",
               'stats' => resumo(total, p), 'superficie' => superficie)
        end
      end
    end
  end
end
