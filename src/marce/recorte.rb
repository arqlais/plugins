# planê.mob — furo no tampo para o bloco que você posicionou (cuba, torneira, cooktop, válvula)
#
# Coloque o seu bloco (de fabricante, da biblioteca ou baixado) onde ele vai ficar, selecione e use
# "Fazer furo no tampo" (botão da barra, menu Extensões ou clique direito). Pode selecionar vários
# blocos de uma vez (cuba + torneira) e, se quiser, o tampo junto. Sem "interseccionar faces": desenha
# só o contorno na face de cima da pedra e empurra até a face de baixo. Não sobra aresta para apagar.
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
      PREF = 'ArqLais_Marce_Recorte'.freeze
      MAX_VERTICES = 30_000

      module_function

      def def_de(e)
        e.respond_to?(:definition) ? e.definition : e.entities.parent
      end

      def entidades(e)
        e.is_a?(Sketchup::Group) ? e.entities : e.definition.entities
      end

      def objeto?(e)
        e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
      end

      def nome_de(e)
        "#{e.name} #{def_de(e).name}".downcase
      end

      # o que é a peça, pelo nome do bloco; sem nome que diga, pelo tamanho (até 12 cm = torneira)
      def classificar(nome, larg_mm, prof_mm)
        n = nome.to_s.downcase
        return :torneira if n =~ /torneira|misturador|monocomando|\bbica\b|filtro|dispenser|dosador|sab[ãa]o|ducha/
        return :cooktop if n =~ /cooktop|cook top|fog[ãa]o|indu[çc]|fogareiro/
        return :valvula if n =~ /v[áa]lvula|ralo/
        return :cuba if n =~ /cuba|\bpia\b|lavat|tanque|gourmet/
        [larg_mm, prof_mm].max <= 120 ? :torneira : :cuba
      end

      def tipo_sugerido(peca)
        n = nome_de(peca)
        return 'cooktop' if n =~ /cooktop|fog[ãa]o|indu/
        return 'apoio' if n =~ /apoio/
        return 'sobrepor' if n =~ /sobrepor/
        return 'sob' if n =~ /sob a pedra|undermount|sob\b/
        'embutir'
      end

      # vários objetos: o de maior área em planta é o tampo, os outros são as peças a furar
      def separar(sel)
        objs = sel.select { |e| objeto?(e) }
        return [objs, nil] if objs.length < 2
        area = ->(e) { e.bounds.width * e.bounds.height }
        tampo = objs.max_by(&area)
        [objs - [tampo], tampo]
      end

      def executar
        model = Sketchup.active_model
        sel = model.selection.to_a
        pecas, tampo = separar(sel)
        faces_sel = sel.grep(Sketchup::Face).select { |f| f.normal.z.abs > 0.99 }
        if pecas.empty?
          UI.messagebox("Selecione o bloco já posicionado em cima do tampo (cuba, torneira, cooktop ou válvula) e clique em Fazer furo no tampo.\n\nPode selecionar vários blocos de uma vez, e o tampo junto se quiser.")
          return
        end
        tipos = pecas.map { |p| classificar(nome_de(p), p.bounds.width.to_mm, p.bounds.height.to_mm) }
        op = opcoes(pecas, tipos)
        return unless op
        msg = furar_tudo(model, pecas, tipos, tampo, faces_sel, op)
        UI.messagebox(msg) if msg
      end

      # só pergunta o que importa: torneira sozinha vai direto, com o diâmetro guardado (35 mm padrão)
      def opcoes(pecas, tipos)
        op = { 'diametro' => Sketchup.read_default(PREF, 'diametro', 35).to_f, 'raio' => Sketchup.read_default(PREF, 'raio', 25).to_f }
        tem_cuba = tipos.any? { |t| %i[cuba cooktop].include?(t) }
        return op unless tem_cuba
        i = tipos.index { |t| %i[cuba cooktop].include?(t) }
        sug = tipos[i] == :cooktop ? 'cooktop' : tipo_sugerido(pecas[i])
        nomes = TIPOS.values.map(&:first)
        campos = ['Tipo', 'Aba / folga (mm, vazio = padrão)', 'Raio dos cantos (mm)']
        valores = [TIPOS[sug][0], '', op['raio'].round.to_s]
        listas = [nomes.join('|'), '', '']
        if tipos.include?(:torneira)
          campos << 'Furo da torneira (Ø mm)'
          valores << op['diametro'].round.to_s
          listas << ''
        else
          campos << 'Furo de torneira atrás da cuba'
          valores << 'Não'
          listas << 'Não|Sim'
        end
        r = UI.inputbox(campos, valores, listas, 'planê.mob · fazer furo no tampo')
        return nil unless r
        op['tipo'] = TIPOS.find { |_, v| v[0] == r[0] }&.first || 'embutir'
        op['aba'] = r[1].to_s.strip.empty? ? TIPOS[op['tipo']][1] : r[1].tr(',', '.').to_f
        op['raio'] = [[r[2].tr(',', '.').to_f, 0].max, 80].min
        if tipos.include?(:torneira)
          op['diametro'] = [[r[3].tr(',', '.').to_f, 10].max, 120].min
        else
          op['torneira_atras'] = r[3].to_s.start_with?('Sim')
        end
        Sketchup.write_default(PREF, 'diametro', op['diametro'])
        Sketchup.write_default(PREF, 'raio', op['raio'])
        op
      end

      # contornos no mundo para cada peça: [pontos, z de referência, nome para a mensagem]
      def contornos_da_peca(peca, tipo, op)
        b = peca.bounds
        case tipo
        when :torneira, :valvula
          c, zmin = base_da_peca(peca)
          d = tipo == :valvula ? 50 : op['diametro']
          [[circulo(c.x, c.y, Util.mm(d / 2.0)), zmin, tipo == :valvula ? 'válvula' : 'torneira']]
        else
          t = tipo == :cooktop ? 'cooktop' : (op['tipo'] || 'embutir')
          if t == 'apoio'
            c, zmin = base_da_peca(peca)
            return [[circulo(c.x, c.y, 25.mm), zmin, 'válvula da cuba de apoio']]
          end
          aba = op['aba'] || TIPOS[t][1]
          lb = def_de(peca).bounds # medidas do próprio bloco: funciona girado em qualquer ângulo
          w = lb.width - Util.mm(2 * aba)
          d = lb.height - Util.mm(2 * aba)
          raise "a aba é maior que #{tipo == :cooktop ? 'o cooktop' : 'a cuba'}" if w <= 0 || d <= 0
          lc = lb.center
          pts = retangulo(lc.x, lc.y, w, d, Util.mm(op['raio'])).map { |p| p.transform(peca.transformation) }
          out = [[pts, b.max.z, tipo == :cooktop ? 'cooktop' : 'cuba']]
          if op['torneira_atras'] && tipo == :cuba
            out << [circulo((b.min.x + b.max.x) / 2, b.max.y + Util.mm(40), Util.mm(17.5)), b.max.z, 'torneira']
          end
          out
        end
      end

      # onde a peça encosta no tampo: o meio dos vértices mais baixos (a base da torneira, não a bica)
      def base_da_peca(peca)
        pts = []
        juntar_vertices(entidades(peca), peca.transformation, pts, 0)
        return [peca.bounds.center, peca.bounds.min.z] if pts.empty?
        zmin = pts.map(&:z).min
        base = pts.select { |p| p.z < zmin + 4.mm }
        xs = base.map(&:x)
        ys = base.map(&:y)
        [Geom::Point3d.new((xs.min + xs.max) / 2, (ys.min + ys.max) / 2, zmin), zmin]
      end

      def juntar_vertices(ents, tr, acc, nivel)
        return if nivel > 6 || acc.length > MAX_VERTICES
        ents.grep(Sketchup::Edge).each do |e|
          acc << e.start.position.transform(tr) << e.end.position.transform(tr)
          return if acc.length > MAX_VERTICES
        end
        ents.each { |e| juntar_vertices(entidades(e), tr * e.transformation, acc, nivel + 1) if objeto?(e) }
      end

      def furar_tudo(model, pecas, tipos, tampo, faces_sel, op)
        feitos = []
        faltou = []
        model.start_operation('planê.mob: furo no tampo', true)
        begin
          pecas.each_with_index do |peca, i|
            contornos_da_peca(peca, tipos[i], op).each do |pts, zref, nome|
              cen = centro(pts)
              alvo = if tampo
                       achar_face(entidades(tampo), tampo.transformation, cen, zref, [tampo], pecas)
                     elsif faces_sel.any?
                       f = faces_sel.find { |fc| fc.classify_point(Geom::Point3d.new(cen.x, cen.y, fc.vertices.first.position.z)) == Sketchup::Face::PointInside }
                       f && [f, f.parent.entities, Geom::Transformation.new, []]
                     else
                       achar_face(model.active_entities, Geom::Transformation.new, cen, zref, [], pecas)
                     end
              if alvo && furar(alvo, pts)
                feitos << nome
              else
                faltou << nome
              end
            end
          end
          raise 'não achei o tampo embaixo do bloco' if feitos.empty?
          model.commit_operation
        rescue StandardError => e
          model.abort_operation
          return "Não foi possível fazer o furo: #{e.message}.\n\nConfira se o bloco está apoiado no tampo (a base dele na face de cima da pedra) e se o tampo é um grupo ou componente com a face de cima plana."
        end
        Sketchup.status_text = "planê.mob: furo feito (#{feitos.join(', ')})"
        return nil if faltou.empty?
        "Furo feito: #{feitos.join(', ')}.\nNão achei o tampo embaixo de: #{faltou.uniq.join(', ')}. Confira se esse bloco está encostado na pedra."
      end

      def centro(pts)
        Geom::Point3d.new(pts.sum(&:x) / pts.length, pts.sum(&:y) / pts.length, 0)
      end

      # procura, também dentro de grupos e componentes (o tampo da planê.mob fica dentro do móvel), a face
      # de cima que contém o ponto e está mais perto da altura de referência da peça (até 8 cm)
      # devolve [face, entities, transformação até o mundo, caminho de instâncias]
      def achar_face(ents, tr, cen, zref, caminho, pecas, nivel = 0, melhor = nil)
        return melhor if nivel > 6
        ents.grep(Sketchup::Face).each do |f|
          next unless f.normal.transform(tr).z > 0.99
          z = f.vertices.first.position.transform(tr).z
          next if (z - zref).abs > 80.mm
          loc = Geom::Point3d.new(cen.x, cen.y, z).transform(tr.inverse)
          next unless f.classify_point(loc) == Sketchup::Face::PointInside
          melhor = [f, ents, tr, caminho, (z - zref).abs] if melhor.nil? || (z - zref).abs < melhor[4]
        end
        ents.each do |e|
          next unless objeto?(e) && !pecas.include?(e) && e.visible?
          bb = e.bounds
          cantos = (0..7).map { |k| bb.corner(k).transform(tr) }
          next unless cen.x.between?(cantos.map(&:x).min - 1.mm, cantos.map(&:x).max + 1.mm) && cen.y.between?(cantos.map(&:y).min - 1.mm, cantos.map(&:y).max + 1.mm)
          melhor = achar_face(entidades(e), tr * e.transformation, cen, zref, caminho + [e], pecas, nivel + 1, melhor)
        end
        melhor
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

      # desenha o contorno na face de cima e empurra até atravessar a pedra
      def furar(alvo, pts_mundo)
        topo, ents, tr, caminho = alvo
        # só o grupo da pedra fica único (as outras cópias do mesmo bloco não ganham o furo)
        # do móvel até a pedra, cada nível fica único (um móvel copiado com Ctrl não ganha o furo nas cópias)
        if caminho.any?
          idx = caminho.each_with_index.map { |inst, i| i.zero? ? nil : entidades(caminho[i - 1]).to_a.index(inst) }
          atual = nil
          caminho.each_with_index do |inst, i|
            inst = entidades(atual).to_a[idx[i]] if atual && idx[i]
            return false unless objeto?(inst)
            inst.make_unique if inst.respond_to?(:make_unique)
            atual = inst
          end
          ents = entidades(atual)
          topo = ents.grep(Sketchup::Face).find { |f| f.normal == topo.normal && f.vertices.first.position == topo.vertices.first.position } || topo
        end
        inv = tr.inverse
        pts = pts_mundo.map { |p| p.transform(inv) }
        z = topo.vertices.first.position.z
        cen = Geom::Point3d.new(pts.sum(&:x) / pts.length, pts.sum(&:y) / pts.length, z)
        baixo = ents.grep(Sketchup::Face).select { |f| f.normal.z < -0.99 && f.vertices.first.position.z < z - 0.1.mm }
                    .select { |f| f.classify_point(Geom::Point3d.new(cen.x, cen.y, f.vertices.first.position.z)) == Sketchup::Face::PointInside }
                    .max_by { |f| f.vertices.first.position.z }
        esp = baixo ? z - baixo.vertices.first.position.z : nil
        return false unless esp && esp > 0
        noplano = pts.map { |p| Geom::Point3d.new(p.x, p.y, z) }
        antes = ents.grep(Sketchup::Face)
        ents.add_face(noplano)
        dentro = (ents.grep(Sketchup::Face) - antes).find { |f| f.normal.z.abs > 0.99 && f.classify_point(cen) == Sketchup::Face::PointInside }
        dentro ||= ents.grep(Sketchup::Face).find { |f| f.normal.z.abs > 0.99 && (f.vertices.first.position.z - z).abs < 0.01.mm && f.classify_point(cen) == Sketchup::Face::PointInside && f.outer_loop.vertices.length == noplano.length }
        return false unless dentro
        dentro.reverse! if dentro.normal.z > 0
        dentro.pushpull(esp)
        true
      end
    end
  end
end
