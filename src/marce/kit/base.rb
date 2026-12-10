# planê.mob · ferramentas — base comum (unidades, operação com um Ctrl+Z, materiais, etiquetas,
# faces selecionadas, matemática 2D, perfil puxado e ferramentas de clique no modelo).
# Veio do plugin antigo (lavi), sem licença, registro, favoritos nem observadores.
require 'json'

module ArqLais
  module Marce
    module Kit
      # quem mostra o resultado de um clique no modelo (a janela das ferramentas liga isto)
      @ouvinte = nil unless instance_variable_defined?(:@ouvinte)
      class << self
        attr_accessor :ouvinte
      end

      def self.avisar(ferr, res)
        @ouvinte.call(ferr, res) if @ouvinte
      rescue StandardError => e
        puts "planê.mob ferramentas: #{e.message}"
      end

      module Base
        SQIN_M2 = 0.00064516

        module_function

        def model
          Sketchup.active_model
        end

        def ident
          Geom::Transformation.new
        end

        # ---- unidades (o SketchUp trabalha em polegadas) ----
        def mm(v)
          v.to_f / 25.4
        end

        def cm(v)
          v.to_f / 2.54
        end

        def to_mm(len)
          len.to_f * 25.4
        end

        def to_cm(len)
          len.to_f * 2.54
        end

        def to_m(len)
          len.to_f * 0.0254
        end

        def m2(area_pol2)
          area_pol2.to_f * SQIN_M2
        end

        def num(v, padrao = 0.0)
          return 1.0 if v == true
          return 0.0 if v == false
          return padrao.to_f if v.nil? || v.to_s.strip.empty?
          v.to_s.tr(',', '.').to_f
        end

        def lig?(v, padrao = false)
          return padrao if v.nil?
          v == true || v == 'true' || v == 1
        end

        # 1234.5 -> "1.234,50"
        def br(v, dec = 2)
          s = format("%.#{dec}f", v.to_f)
          int, frac = s.split('.')
          neg = int.start_with?('-')
          int = int.delete('-').reverse.scan(/\d{1,3}/).join('.').reverse
          out = (neg ? '-' : '') + int
          dec > 0 ? "#{out},#{frac}" : out
        end

        # tudo numa operação só: um Ctrl+Z desfaz; em caso de erro nada fica pela metade
        def operacao(nome)
          m = model
          m.start_operation(nome, true)
          begin
            r = yield
            m.commit_operation
            r
          rescue StandardError => e
            m.abort_operation
            raise e
          end
        end

        # ---- materiais e etiquetas (sempre "planê.mob · …") ----
        def cor_hex(hex)
          h = hex.to_s.delete('#')
          h = 'cccccc' unless h =~ /\A[0-9a-fA-F]{6}\z/
          Sketchup::Color.new(h[0, 2].to_i(16), h[2, 2].to_i(16), h[4, 2].to_i(16))
        end

        def material(nome, hex, alpha = nil)
          mats = model.materials
          mat = mats[nome]
          unless mat
            mat = mats.add(nome)
            mat.color = cor_hex(hex)
            mat.alpha = alpha if alpha
          end
          mat
        end

        def etiqueta(nome)
          model.layers[nome] || model.layers.add(nome)
        end

        # marca o que a ferramenta criou (no dicionário da planê.mob)
        def marcar(ent, tipo, dados = {})
          ent.set_attribute(DICT, 'kit', tipo.to_s)
          dados.each { |k, v| ent.set_attribute(DICT, k.to_s, v) }
          ent
        end

        def tipo_de(ent)
          ent.get_attribute(DICT, 'kit')
        end

        # ---- seleção ----
        def selecao
          model.selection
        end

        def instancia?(e)
          e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
        end

        def entidades_de(e)
          e.is_a?(Sketchup::Group) ? e.entities : e.definition.entities
        end

        # faces selecionadas (soltas, ou dentro de grupos/componentes selecionados), com a
        # transformação até o contexto aberto
        def faces_selecionadas
          sel = selecao.to_a
          faces = sel.grep(Sketchup::Face).map { |f| [f, ident] }
          if faces.empty?
            sel.select { |e| instancia?(e) }.each do |inst|
              entidades_de(inst).grep(Sketchup::Face).each { |f| faces << [f, inst.transformation] }
            end
          end
          faces
        end

        def deitada?(face, tr = ident)
          n = face.normal.transform(tr).normalize
          n.z.abs > 0.98
        end

        def ok(msg, extra = {})
          { 'ok' => true, 'msg' => msg }.merge(extra)
        end

        def erro(msg, extra = {})
          { 'ok' => false, 'msg' => msg }.merge(extra)
        end
      end

      # ---------------------------------------------------------------- 2D
      # pontos como [x, y]; a parte de referencial de face precisa do SketchUp
      module Geom2
        EPS = 1e-9

        module_function

        def area_com_sinal(poly)
          s = 0.0
          poly.each_with_index do |p, i|
            q = poly[(i + 1) % poly.size]
            s += p[0] * q[1] - q[0] * p[1]
          end
          s / 2.0
        end

        def area(poly)
          area_com_sinal(poly).abs
        end

        def anti_horario(poly)
          area_com_sinal(poly) < 0 ? poly.reverse : poly
        end

        def sub(a, b)
          [a[0] - b[0], a[1] - b[1]]
        end

        def add(a, b)
          [a[0] + b[0], a[1] + b[1]]
        end

        def mul(a, k)
          [a[0] * k, a[1] * k]
        end

        def dot(a, b)
          a[0] * b[0] + a[1] * b[1]
        end

        def cross(a, b)
          a[0] * b[1] - a[1] * b[0]
        end

        def len(a)
          Math.sqrt(dot(a, a))
        end

        def unit(a)
          l = len(a)
          l < EPS ? [0.0, 0.0] : [a[0] / l, a[1] / l]
        end

        # normal à esquerda de uma direção
        def esquerda(a)
          [-a[1], a[0]]
        end

        def girar(p, ang, c = [0.0, 0.0])
          s = Math.sin(ang)
          co = Math.cos(ang)
          x = p[0] - c[0]
          y = p[1] - c[1]
          [c[0] + x * co - y * s, c[1] + x * s + y * co]
        end

        # interseção das retas (p + t*r) e (q + u*s)
        def cruzamento(p, r, q, s)
          d = cross(r, s)
          return nil if d.abs < EPS
          t = cross(sub(q, p), s) / d.to_f
          add(p, mul(r, t))
        end

        # desloca a polilinha d para a esquerda (d negativo = direita), cantos em meia-esquadria
        def deslocar(pts, d, fechado = false, limite = 4.0)
          n = pts.size
          return pts.dup if n < 2
          segs = []
          conta = fechado ? n : n - 1
          conta.times do |i|
            a = pts[i]
            b = pts[(i + 1) % n]
            dir = unit(sub(b, a))
            segs << [add(a, mul(esquerda(dir), d)), dir]
          end
          out = []
          n.times do |i|
            if !fechado && i.zero?
              out << segs[0][0]
            elsif !fechado && i == n - 1
              ult = segs[-1]
              out << add(ult[0], mul(ult[1], len(sub(pts[-1], pts[-2]))))
            else
              ant = segs[(i - 1) % conta]
              cur = segs[i % conta]
              x = cruzamento(ant[0], ant[1], cur[0], cur[1])
              out << (x.nil? || len(sub(x, pts[i])) > limite * d.abs ? add(pts[i], mul(esquerda(cur[1]), d)) : x)
            end
          end
          out
        end

        # Sutherland–Hodgman: recorta 'sujeito' pelo polígono convexo 'janela' (anti-horário)
        def recortar(sujeito, janela)
          saida = sujeito
          janela.each_with_index do |a, i|
            b = janela[(i + 1) % janela.size]
            entrada = saida
            saida = []
            break if entrada.empty?
            s = entrada[-1]
            entrada.each do |e|
              e_in = cross(sub(b, a), sub(e, a)) >= -EPS
              s_in = cross(sub(b, a), sub(s, a)) >= -EPS
              if e_in
                saida << seg_reta(s, e, a, b) unless s_in
                saida << e
              elsif s_in
                saida << seg_reta(s, e, a, b)
              end
              s = e
            end
          end
          saida.compact
        end

        def seg_reta(p1, p2, a, b)
          cruzamento(p1, sub(p2, p1), a, sub(b, a)) || p2
        end

        def dentro?(pt, poly)
          dentro = false
          j = poly.size - 1
          poly.each_with_index do |pi, i|
            pj = poly[j]
            if ((pi[1] > pt[1]) != (pj[1] > pt[1])) &&
               (pt[0] < (pj[0] - pi[0]) * (pt[1] - pi[1]) / (pj[1] - pi[1] + 0.0) + pi[0])
              dentro = !dentro
            end
            j = i
          end
          dentro
        end

        def caixa(poly)
          xs = poly.map { |p| p[0] }
          ys = poly.map { |p| p[1] }
          [xs.min, ys.min, xs.max, ys.max]
        end

        def centro(poly)
          [poly.sum { |p| p[0] } / poly.size.to_f, poly.sum { |p| p[1] } / poly.size.to_f]
        end

        # tira pontos repetidos e alinhados
        def limpar(poly, tol = 1e-4)
          pts = []
          poly.each { |p| pts << p if pts.empty? || len(sub(p, pts[-1])) > tol }
          pts.pop if pts.size > 1 && len(sub(pts[0], pts[-1])) <= tol
          mudou = true
          while mudou && pts.size > 3
            mudou = false
            pts.each_index do |i|
              a = pts[i - 1]
              b = pts[i]
              c = pts[(i + 1) % pts.size]
              next unless cross(sub(b, a), sub(c, b)).abs < tol * tol * 10
              pts.delete_at(i)
              mudou = true
              break
            end
          end
          pts
        end

        # ---- referencial da face (coordenadas do contexto) ----
        # piso/teto: u = X, v = Y ; parede: u = horizontal, v = para cima
        def referencial(face, tr)
          n = face.normal.transform(tr).normalize
          origem = face.vertices[0].position.transform(tr)
          if n.z.abs > 0.98
            u = Geom::Vector3d.new(1, 0, 0)
            v = n.z > 0 ? Geom::Vector3d.new(0, 1, 0) : Geom::Vector3d.new(0, -1, 0)
          else
            u = Geom::Vector3d.new(0, 0, 1).cross(n)
            u = Geom::Vector3d.new(1, 0, 0) if u.length < 1e-6
            u = u.normalize
            v = n.cross(u).normalize
          end
          { origem: origem, u: u, v: v, n: n }
        end

        def para_2d(pt, fr)
          d = fr[:origem].vector_to(pt)
          [d.dot(fr[:u]), d.dot(fr[:v])]
        end

        def para_3d(p, fr, alto = 0.0)
          o = fr[:origem]
          Geom::Point3d.new(
            o.x + fr[:u].x * p[0] + fr[:v].x * p[1] + fr[:n].x * alto,
            o.y + fr[:u].y * p[0] + fr[:v].y * p[1] + fr[:n].y * alto,
            o.z + fr[:u].z * p[0] + fr[:v].z * p[1] + fr[:n].z * alto
          )
        end

        # contorno e furos da face em 2D
        def contornos_2d(face, tr, fr)
          fora = face.outer_loop.vertices.map { |vx| para_2d(vx.position.transform(tr), fr) }
          furos = face.loops.reject(&:outer?).map { |lp| lp.vertices.map { |vx| para_2d(vx.position.transform(tr), fr) } }
          [fora, furos]
        end
      end

      # ---------------------------------------------------------------- perfil puxado
      # (moldura de teto): cantos em meia-esquadria
      module Sweep
        G = Geom2

        module_function

        # caminho 2D com o ambiente à ESQUERDA; perfil [[u, v], ...] fechado
        # para3: ->(ponto2d, v) { Geom::Point3d } · devolve o comprimento do caminho
        def puxar(ents, caminho, fechado, perfil, para3)
          caminho = sem_repetidos(caminho, fechado)
          n = caminho.size
          return 0.0 if n < 2 || perfil.size < 3
          segs = fechado ? n : n - 1
          dirs = (0...segs).map { |i| G.unit(G.sub(caminho[(i + 1) % n], caminho[i])) }
          esq = dirs.map { |d| G.esquerda(d) }
          meia = (0...n).map do |k|
            if !fechado && k.zero? then esq[0]
            elsif !fechado && k == n - 1 then esq[segs - 1]
            else
              a = esq[(k - 1) % segs]
              b = esq[k % segs]
              den = 1.0 + G.dot(a, b)
              den < 1e-6 ? a : G.mul(G.add(a, b), 1.0 / den)
            end
          end
          aneis = (0...n).map { |k| perfil.map { |u, v| para3.call(G.add(caminho[k], G.mul(meia[k], u)), v) } }
          m = perfil.size
          segs.times do |i|
            r0 = aneis[i]
            r1 = aneis[(i + 1) % n]
            m.times { |j| quad(ents, r0[j], r0[(j + 1) % m], r1[(j + 1) % m], r1[j]) }
          end
          unless fechado
            [aneis[0], aneis[-1]].each do |r|
              begin
                ents.add_face(r)
              rescue ArgumentError
                nil
              end
            end
          end
          (0...segs).sum { |i| G.len(G.sub(caminho[(i + 1) % n], caminho[i])) }
        end

        def quad(ents, a, b, c, d)
          ents.add_face(a, b, c, d)
        rescue ArgumentError
          # fora do plano (ou degenerado): dois triângulos
          [[a, b, c], [a, c, d]].each do |t|
            begin
              ents.add_face(t)
            rescue ArgumentError
              nil
            end
          end
        end

        def sem_repetidos(caminho, fechado)
          out = []
          caminho.each { |q| out << q if out.empty? || G.len(G.sub(q, out[-1])) > 1e-4 }
          out.pop if fechado && out.size > 2 && G.len(G.sub(out[0], out[-1])) < 1e-4
          out
        end

        # arco de centro (cx, cy) e raio r, de a0 até a1 (graus), em n passos
        def arco(cx, cy, r, a0, a1, n = 6)
          (0..n).map do |i|
            t = (a0 + (a1 - a0) * i / n.to_f) * Math::PI / 180
            [cx + r * Math.cos(t), cy + r * Math.sin(t)]
          end
        end
      end

      # ---------------------------------------------------------------- cliques no modelo
      module Pickers
        ROSE = [214, 179, 171].freeze
        AZUL = [62, 75, 87].freeze

        def self.cor(rgb)
          Sketchup::Color.new(*rgb)
        end

        # leva a transformação do pick_helper (mundo) para o contexto aberto
        def self.no_contexto(tr)
          m = Sketchup.active_model
          return tr unless m.respond_to?(:edit_transform)
          m.edit_transform.inverse * tr
        end

        # Clica numa face, também dentro de grupos e componentes. A face debaixo do mouse fica
        # contornada; um clique chama o bloco com (face, transformação até o contexto aberto, ponto).
        class FacePicker
          def initialize(ajuda, &ao_clicar)
            @ajuda = ajuda
            @ao_clicar = ao_clicar
            @ip = Sketchup::InputPoint.new
            @face = nil
            @tr = nil
          end

          def activate
            Sketchup.status_text = "#{@ajuda} · Esc cancela"
          end

          def resume(_view)
            activate
          end

          def deactivate(view)
            view.invalidate
          end

          def achar(view, x, y)
            ph = view.pick_helper
            ph.do_pick(x, y)
            face = ph.picked_face
            return [nil, nil] unless face
            tr = nil
            ph.count.times do |i|
              caminho = ph.path_at(i)
              next unless caminho && caminho.include?(face)
              tr = ph.transformation_at(i)
              break
            end
            [face, tr || Geom::Transformation.new]
          end

          def onMouseMove(_flags, x, y, view)
            @ip.pick(view, x, y)
            @face, @tr = achar(view, x, y)
            view.tooltip = @face ? 'clique para escolher esta face' : ''
            view.invalidate
          end

          def onLButtonDown(_flags, x, y, view)
            face, tr = achar(view, x, y)
            @ip.pick(view, x, y)
            return UI.beep unless face
            pt = @ip.valid? ? @ip.position : face.bounds.center.transform(tr)
            mundo_para_ctx = Pickers.no_contexto(Geom::Transformation.new)
            @ao_clicar.call(face, Pickers.no_contexto(tr), pt.transform(mundo_para_ctx))
            view.invalidate
          end

          def onCancel(_reason, _view)
            Sketchup.active_model.select_tool(nil)
          end

          def getExtents
            bb = Geom::BoundingBox.new
            @face.outer_loop.vertices.each { |v| bb.add(v.position.transform(@tr)) } if @face && @face.valid?
            bb
          end

          def draw(view)
            @ip.draw(view) if @ip.valid?
            return unless @face && @face.valid?
            pts = @face.outer_loop.vertices.map { |v| v.position.transform(@tr) }
            return if pts.size < 3
            view.line_stipple = ''
            view.line_width = 4
            view.drawing_color = Pickers.cor(ROSE)
            view.draw(GL_LINE_LOOP, pts)
            view.line_width = 1.5
            view.drawing_color = Pickers.cor(AZUL)
            view.draw(GL_LINE_LOOP, pts)
          end
        end

        # Clica pontos em sequência (1 = ponto inicial; 2 = direção).
        # Enter termina, Backspace volta um ponto, Esc cancela.
        class PointPicker
          def initialize(ajuda, max: 1, &ao_terminar)
            @ajuda = ajuda
            @max = max
            @ao_terminar = ao_terminar
            @pts = []
            @ip = Sketchup::InputPoint.new
            @ip_ant = Sketchup::InputPoint.new
          end

          def activate
            @pts = []
            Sketchup.status_text = "#{@ajuda} · Esc cancela"
          end

          def resume(view)
            Sketchup.status_text = "#{@ajuda} · Esc cancela"
            view.invalidate
          end

          def deactivate(view)
            view.invalidate
          end

          def onMouseMove(_flags, x, y, view)
            @pts.empty? ? @ip.pick(view, x, y) : @ip.pick(view, x, y, @ip_ant)
            view.tooltip = @ip.tooltip if @ip.valid?
            view.invalidate
          end

          def onLButtonDown(_flags, x, y, view)
            @pts.empty? ? @ip.pick(view, x, y) : @ip.pick(view, x, y, @ip_ant)
            return unless @ip.valid?
            @pts << @ip.position
            @ip_ant.copy!(@ip)
            return terminar if @pts.size >= @max
            view.invalidate
          end

          def onKeyDown(key, _repeat, _flags, view)
            return unless key == 8
            @pts.pop
            view.invalidate
          end

          def onCancel(_reason, view)
            @pts = []
            Sketchup.active_model.select_tool(nil)
            view.invalidate
          end

          def terminar
            pts = @pts.dup
            @pts = []
            Sketchup.active_model.select_tool(nil)
            para_ctx = Pickers.no_contexto(Geom::Transformation.new)
            @ao_terminar.call(pts.map { |p| p.transform(para_ctx) }) if pts.size >= @max
          end

          def draw(view)
            @ip.draw(view) if @ip.valid?
            return if @pts.empty?
            view.line_width = 3
            view.drawing_color = Pickers.cor(ROSE)
            linha = @pts + (@ip.valid? ? [@ip.position] : [])
            view.draw(GL_LINE_STRIP, linha) if linha.size >= 2
            view.draw_points(@pts, 8, 2, Pickers.cor(AZUL))
          end

          def getExtents
            bb = Geom::BoundingBox.new
            @pts.each { |p| bb.add(p) }
            bb.add(@ip.position) if @ip.valid?
            bb
          end
        end
      end
    end
  end
end
