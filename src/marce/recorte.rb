# planê.mob — recorte de cuba, cooktop ou torneira em qualquer tampo (pedra modelada à mão ou da planê.mob)
#
# Sem "interseccionar faces": desenha só o contorno do recorte na face de cima do tampo e empurra
# até a face de baixo. Não sobra aresta solta. Selecione o tampo e a cuba (ou só a cuba, em cima do
# tampo) e use Extensões → planê.mob → Encaixar cuba no tampo.
module ArqLais
  module Marce
    module Recorte
      TIPOS = {
        'embutir' => ['Cuba de embutir (aba sobre a pedra)', 15],
        'sobrepor' => ['Cuba de sobrepor', 20],
        'sob' => ['Cuba sob a pedra (undermount)', -5],
        'apoio' => ['Cuba de apoio (só o furo da válvula)', nil],
        'cooktop' => ['Cooktop', 30]
      }.freeze

      module_function

      def def_de(e)
        e.respond_to?(:definition) ? e.definition : e.entities.parent
      end

      def entidades(e)
        e.is_a?(Sketchup::Group) ? e.entities : e.definition.entities
      end

      # o tampo é o outro objeto selecionado; sem ele, o que está logo embaixo da cuba
      def achar(model)
        sel = model.selection.to_a
        objs = sel.select { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
        faces = sel.grep(Sketchup::Face)
        nome = ->(e) { "#{e.name} #{def_de(e).name}".downcase }
        peca = objs.find { |e| nome.call(e) =~ /cuba|pia|lavat|cooktop|fog[ãa]o|tanque/ } || objs.min_by { |e| e.bounds.diagonal }
        return [nil, nil, nil] unless peca
        tampo = (objs - [peca]).max_by { |e| e.bounds.diagonal }
        alvo_faces = nil
        if !tampo && faces.any?
          alvo_faces = faces
        elsif !tampo
          c = peca.bounds.center
          tampo = model.active_entities.select { |e| (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e != peca }
                       .select { |e| b = e.bounds; c.x.between?(b.min.x, b.max.x) && c.y.between?(b.min.y, b.max.y) && b.max.z <= peca.bounds.max.z + 1.mm }
                       .min_by { |e| (e.bounds.max.z - peca.bounds.max.z).abs }
        end
        [peca, tampo, alvo_faces]
      end

      def tipo_sugerido(peca)
        n = "#{peca.name} #{def_de(peca).name}".downcase
        return 'cooktop' if n =~ /cooktop|fog[ãa]o|indu/
        return 'apoio' if n =~ /apoio/
        return 'sobrepor' if n =~ /sobrepor/
        return 'sob' if n =~ /sob a pedra|undermount|sob\b/
        'embutir'
      end

      def executar
        model = Sketchup.active_model
        peca, tampo, faces_sel = achar(model)
        unless peca && (tampo || faces_sel)
          UI.messagebox("Selecione o tampo e a cuba (ou o cooktop).\n\nDica: com a cuba já posicionada em cima do tampo, selecionar só a cuba também funciona.")
          return
        end
        nomes = TIPOS.values.map(&:first)
        sug = TIPOS[tipo_sugerido(peca)][0]
        r = UI.inputbox(['Tipo', 'Aba / folga (mm)', 'Furo de torneira atrás', 'Raio dos cantos (mm)'],
                        [sug, '', 'Não', '25'], [nomes.join('|'), '', 'Não|Sim, Ø 35 mm', ''], 'planê.mob · encaixar no tampo')
        return unless r
        tipo = TIPOS.find { |_, v| v[0] == r[0] }&.first || 'embutir'
        aba = r[1].to_s.strip.empty? ? TIPOS[tipo][1] : r[1].tr(',', '.').to_f
        torneira = r[2].to_s.start_with?('Sim')
        raio = [[r[3].tr(',', '.').to_f, 0].max, 80].min
        msg = recortar(model, peca, tampo, faces_sel, tipo, aba, torneira, raio)
        UI.messagebox(msg) if msg
      end

      # contorno (pontos no mundo) e recorte em cada face de cima do tampo que o contém
      def recortar(model, peca, tampo, faces_sel, tipo, aba, torneira, raio)
        b = peca.bounds
        cx = (b.min.x + b.max.x) / 2
        cy = (b.min.y + b.max.y) / 2
        larg = b.width.to_mm
        prof = b.height.to_mm
        model.start_operation('planê.mob: recorte no tampo', true)
        begin
          if tampo
            tampo.make_unique if tampo.respond_to?(:make_unique)
            ents = entidades(tampo)
            tr = tampo.transformation
          else
            ents = faces_sel.first.parent.entities
            tr = Geom::Transformation.new
          end
          inv = tr.inverse
          contornos = []
          if tipo == 'apoio'
            contornos << circulo(cx, cy, 25.mm)
          else
            w = Util.mm(larg - 2 * aba)
            d = Util.mm(prof - 2 * aba)
            raise 'a aba é maior que a cuba' if w <= 0 || d <= 0
            contornos << retangulo(cx, cy, w, d, Util.mm(raio))
          end
          if torneira && tipo != 'cooktop'
            contornos << circulo(cx, b.max.y + Util.mm(40), Util.mm(17.5))
          end
          feitos = 0
          contornos.each { |pts| feitos += 1 if furar(ents, pts.map { |p| p.transform(inv) }) }
          raise 'não achei a face de cima do tampo sob a peça' if feitos.zero?
          model.commit_operation
          nil
        rescue StandardError => e
          model.abort_operation
          "Não foi possível recortar: #{e.message}.\n\nConfira se a peça está em cima do tampo e se o tampo é um grupo ou componente com a face de cima plana."
        end
      end

      def retangulo(cx, cy, w, d, r)
        r = [r, w / 2 - 0.1, d / 2 - 0.1].min
        pts = []
        [[cx + w / 2 - r, cy + d / 2 - r, 0], [cx - w / 2 + r, cy + d / 2 - r, 90], [cx - w / 2 + r, cy - d / 2 + r, 180], [cx + w / 2 - r, cy - d / 2 + r, 270]].each do |px, py, a0|
          if r > 0.5.mm
            7.times { |k| a = (a0 + 90.0 * k / 6).degrees; pts << Geom::Point3d.new(px + Math.cos(a) * r, py + Math.sin(a) * r, 0) }
          else
            pts << Geom::Point3d.new(px, py, 0)
          end
        end
        pts
      end

      def circulo(cx, cy, r)
        Array.new(24) { |k| a = 2 * Math::PI * k / 24; Geom::Point3d.new(cx + Math.cos(a) * r, cy + Math.sin(a) * r, 0) }
      end

      # acha a face de cima que contém o centro, desenha o contorno nela e empurra até atravessar
      def furar(ents, pts)
        cen = Geom::Point3d.new(pts.sum(&:x) / pts.length, pts.sum(&:y) / pts.length, 0)
        topo = ents.grep(Sketchup::Face).select { |f| f.normal.z > 0.99 }
                   .select { |f| f.classify_point(Geom::Point3d.new(cen.x, cen.y, f.vertices.first.position.z)) == Sketchup::Face::PointInside }
                   .max_by { |f| f.vertices.first.position.z }
        return false unless topo
        z = topo.vertices.first.position.z
        # espessura: a face de baixo, logo abaixo do centro
        baixo = ents.grep(Sketchup::Face).select { |f| f.normal.z < -0.99 && f.vertices.first.position.z < z - 0.1.mm }
                    .select { |f| f.classify_point(Geom::Point3d.new(cen.x, cen.y, f.vertices.first.position.z)) == Sketchup::Face::PointInside }
                    .max_by { |f| f.vertices.first.position.z }
        esp = baixo ? z - baixo.vertices.first.position.z : nil
        return false unless esp && esp > 0
        noplano = pts.map { |p| Geom::Point3d.new(p.x, p.y, z) }
        antes = ents.grep(Sketchup::Face)
        ents.add_face(noplano)
        # a face nova de dentro do contorno (a que contém o centro e não existia antes)
        dentro = (ents.grep(Sketchup::Face) - antes).find { |f| f.normal.z.abs > 0.99 && f.classify_point(Geom::Point3d.new(cen.x, cen.y, z)) == Sketchup::Face::PointInside }
        dentro ||= ents.grep(Sketchup::Face).find { |f| f.normal.z.abs > 0.99 && (f.vertices.first.position.z - z).abs < 0.01.mm && f.classify_point(Geom::Point3d.new(cen.x, cen.y, z)) == Sketchup::Face::PointInside && f.outer_loop.vertices.length == noplano.length }
        return false unless dentro
        dentro.reverse! if dentro.normal.z > 0
        dentro.pushpull(esp)
        true
      end
    end
  end
end
