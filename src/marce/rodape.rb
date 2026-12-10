# planê.mob — rodapé de parede (fora da marcenaria): escolhe o perfil e passa em volta do piso
#
# Selecione o piso (face) para correr o rodapé em todo o contorno, ou só as arestas do piso onde
# ele vai (deixe de fora os vãos de porta), ou as paredes. O perfil fica do lado de fora da parede,
# virado para o ambiente; vários trechos de uma vez fecham os cantos em meia-esquadria.
module ArqLais
  module Marce
    module Rodape
      PERFIS = {
        'reto' => 'Reto',
        'friso' => 'Com friso',
        'chanfro' => 'Chanfrado',
        'boleado' => 'Boleado (clássico)',
        'duplo' => 'Dois frisos'
      }.freeze
      CORES = {
        'branco' => ['Branco', [245, 244, 240]], 'offwhite' => ['Off-white', [236, 230, 218]], 'preto' => ['Preto', [35, 35, 35]],
        'cinza' => ['Cinza', [150, 150, 148]], 'madeira' => ['Madeira', [176, 136, 98]]
      }.freeze
      @dlg = nil unless instance_variable_defined?(:@dlg)

      module_function

      # perfil 2D (mm): u = da parede para dentro do ambiente, v = altura
      def perfil(tipo, alt, esp)
        alt = alt.to_f
        esp = esp.to_f
        case tipo
        when 'friso'
          f = [alt - 18, alt * 0.7].min
          [[0, 0], [esp, 0], [esp, f], [esp - 2, f], [esp - 2, f + 3], [esp, f + 3], [esp, alt], [0, alt]]
        when 'duplo'
          f1 = alt - 14
          f2 = alt - 26
          [[0, 0], [esp, 0], [esp, f2], [esp - 2, f2], [esp - 2, f2 + 3], [esp, f2 + 3], [esp, f1], [esp - 2, f1], [esp - 2, f1 + 3], [esp, f1 + 3], [esp, alt], [0, alt]]
        when 'chanfro'
          c = [esp * 0.6, 8].min
          [[0, 0], [esp, 0], [esp, alt - c], [esp - c, alt], [0, alt]]
        when 'boleado'
          r = esp * 0.85
          pts = [[0, 0], [esp, 0], [esp, alt - r]]
          9.times { |k| a = Math::PI / 2 * (k + 1) / 9; pts << [esp - r + r * Math.cos(a), alt - r + r * Math.sin(a)] }
          pts << [0, alt]
          pts
        else
          [[0, 0], [esp, 0], [esp, alt], [0, alt]]
        end
      end

      def abrir
        if @dlg && @dlg.visible?
          @dlg.bring_to_front
          return
        end
        @dlg = UI::HtmlDialog.new(dialog_title: 'planê.mob · rodapé', preferences_key: 'ArqLais_Marce_Rodape', scrollable: true, resizable: false,
                                  width: 400, height: 760, style: UI::HtmlDialog::STYLE_UTILITY)
        @dlg.set_file(File.join(PASTA_UI, 'rodape.html'))
        @dlg.add_action_callback('aplicar') do |_c, j|
          r = aplicar(Sketchup.active_model, Util.ler_json(j) || {})
          @dlg.execute_script("rodapeFeito(#{Util.json(r)})")
        end
        @dlg.show
      end

      # ---------- geometria pura (mm, plano XY): testável fora do SketchUp ----------

      # ponto do perfil numa ponta do trecho. v = vértice; n1/o1 = lado de dentro e recuo deste trecho;
      # n2/o2 = do trecho vizinho que encontra neste vértice (nil = ponta solta, corte reto).
      # Com vizinho, é o encontro das duas linhas paralelas às paredes: meia-esquadria exata,
      # tanto no canto de dentro quanto no de fora (pilar, quina).
      def ponta(v, n1, o1, u, n2 = nil, o2 = nil)
        c1 = o1 + u
        if n2
          c2 = o2 + u
          det = n1[0] * n2[1] - n1[1] * n2[0]
          if det.abs > 0.05
            x = (c1 * n2[1] - c2 * n1[1]) / det
            y = (n1[0] * c2 - n2[0] * c1) / det
            return [v[0] + x, v[1] + y] if Math.hypot(x, y) < 8 * (c1.abs + c2.abs + 20)
          end
        end
        [v[0] + n1[0] * c1, v[1] + n1[1] * c1]
      end

      def chave(p)
        [(p[0] * 2).round, (p[1] * 2).round, ((p[2] || 0) * 2).round]
      end

      # para cada trecho {a:, b:, n:, o:} acha o vizinho em cada ponta (só quando exatamente dois
      # trechos se encontram ali; três ou mais, ou um só, a ponta fica reta)
      def vizinhos(trechos)
        mapa = Hash.new { |h, k| h[k] = [] }
        trechos.each_with_index { |t, i| mapa[chave(t[:a])] << i; mapa[chave(t[:b])] << i }
        trechos.each_with_index.map do |t, i|
          [t[:a], t[:b]].map do |p|
            l = mapa[chave(p)]
            l.length == 2 ? (l - [i]).first : nil
          end
        end
      end

      # contornos 3D (mm) das duas pontas de cada trecho
      def contornos(trechos, prf)
        viz = vizinhos(trechos)
        trechos.each_with_index.map do |t, i|
          pontas = [t[:a], t[:b]].each_with_index.map do |v, k|
            j = viz[i][k]
            nb = j && trechos[j]
            prf.map do |u, h|
              xy = nb ? ponta(v, t[:n], t[:o], u, nb[:n], nb[:o]) : ponta(v, t[:n], t[:o], u)
              [xy[0], xy[1], (v[2] || 0) + h]
            end
          end
          # canto muito fechado em trecho curto pode inverter o perfil: aí corta reto
          d = [t[:b][0] - t[:a][0], t[:b][1] - t[:a][1]]
          ok = pontas[0].zip(pontas[1]).all? { |p, q| (q[0] - p[0]) * d[0] + (q[1] - p[1]) * d[1] > 0.5 }
          unless ok
            pontas = [t[:a], t[:b]].map { |v| prf.map { |u, h| xy = ponta(v, t[:n], t[:o], u); [xy[0], xy[1], (v[2] || 0) + h] } }
          end
          pontas
        end
      end

      # perfil no sentido anti-horário (u, v): a normal de fora de cada lado sai certa
      def anti_horario(prf)
        area = 0.0
        prf.each_with_index { |p, k| q = prf[(k + 1) % prf.length]; area += p[0] * q[1] - q[0] * p[1] }
        area < 0 ? prf.reverse : prf
      end

      # ---------- seleção ----------

      def horizontal?(e)
        e.line[1].z.abs < 0.01
      end

      # trechos a usar: arestas do piso, contorno do piso (com pilares) ou a base das paredes selecionadas
      def arestas_selecionadas(model)
        sel = model.selection.to_a
        pares = []
        vistos = {}
        juntar = lambda do |e, piso, parede|
          next if vistos[e] || !horizontal?(e) || e.length < 1.mm
          vistos[e] = true
          pares << [e, piso, parede]
        end
        sel.grep(Sketchup::Face).each do |f|
          if f.normal.z.abs > 0.9
            f.loops.each { |lp| lp.edges.each { |e| juntar.call(e, f, nil) } }
          elsif f.normal.z.abs < 0.2
            # parede: a aresta mais baixa
            zmin = f.vertices.map { |v| v.position.z }.min
            f.edges.each { |e| juntar.call(e, nil, f) if (e.start.position.z - zmin).abs < 1.mm && (e.end.position.z - zmin).abs < 1.mm }
          end
        end
        sel.grep(Sketchup::Edge).each do |e|
          pisos = e.faces.select { |fc| fc.normal.z.abs > 0.9 }
          paredes = e.faces.select { |fc| fc.normal.z.abs < 0.2 }
          juntar.call(e, pisos.length == 1 ? pisos.first : nil, paredes.length == 1 ? paredes.first : nil)
        end
        pares
      end

      # olha para os dois lados da aresta, um pouco acima do piso: do lado da parede o raio sai por
      # dentro do material e bate no verso de uma face; do lado do ambiente bate na frente de algo longe
      def olhar(model, origem, dir)
        tr = model.edit_transform
        o = origem.transform(tr)
        d = dir.transform(tr)
        r = model.raytest([o, d], true)
        return nil unless r
        pt, caminho = r
        ent = caminho.last
        return nil unless ent.is_a?(Sketchup::Face)
        t = Geom::Transformation.new
        caminho[0..-2].each { |x| t *= x.transformation if x.respond_to?(:transformation) }
        nrm = ent.normal.transform(t)
        { dist: o.distance(pt), verso: nrm.dot(d) > 0.2 }
      rescue StandardError
        nil
      end

      # lado do ambiente (vetor) e recuo (polegadas) de um trecho
      def lado(model, e, piso, parede, inverter)
        a = e.start.position
        b = e.end.position
        dir = a.vector_to(b).normalize
        p = Geom::Vector3d.new(-dir.y, dir.x, 0)
        meio = Geom::Point3d.new((a.x + b.x) / 2, (a.y + b.y) / 2, a.z)
        alto = Geom::Vector3d.new(0, 0, 40.mm)
        olhos = [p, p.reverse].map { |s| olhar(model, meio.offset(alto).offset(s, 1.mm), s) }
        solido = olhos.map { |h| h && h[:verso] && h[:dist] < 500.mm }
        no_piso = [p, p.reverse].map { |s| piso && piso.classify_point(meio.offset(s, 5.mm)) == Sketchup::Face::PointInside }
        n = nil
        recuo = 0
        if solido[0] != solido[1]
          k = solido[0] ? 0 : 1
          if no_piso[k] && !no_piso[1 - k] && olhos[k][:dist] < 500.mm
            # o piso passa por baixo da parede: a aresta está na face de fora; puxa para a face de dentro
            n = k.zero? ? p : p.reverse
            recuo = olhos[k][:dist] + 1.mm
          else
            n = k.zero? ? p.reverse : p
          end
        elsif no_piso[0] != no_piso[1]
          n = no_piso[0] ? p : p.reverse
        elsif parede
          w = Geom::Vector3d.new(parede.normal.x, parede.normal.y, 0)
          n = w.dot(p) >= 0 ? p : p.reverse
        else
          n = p
        end
        n = n.reverse if inverter
        recuo = 0 if inverter
        [n, recuo]
      end

      def aplicar(model, op)
        pares = arestas_selecionadas(model)
        return { 'ok' => false, 'msg' => 'Selecione o piso (face), as arestas do piso ou as paredes onde vai o rodapé.' } if pares.empty?
        alt = [[op['altura'].to_f, 30].max, 400].min
        esp = [[op['espessura'].to_f, 8].max, 40].min
        tipo = PERFIS.key?(op['perfil']) ? op['perfil'] : 'reto'
        cor = CORES[op['cor']] || CORES['branco']
        prf = anti_horario(perfil(tipo, alt, esp))
        # tudo calculado antes de criar qualquer coisa (o raio não pode bater no rodapé novo)
        puxados = 0
        trechos = pares.map do |e, piso, parede|
          n, recuo = lado(model, e, piso, parede, op['inverter'])
          puxados += 1 if recuo > 0
          a = e.start.position
          b = e.end.position
          { a: [a.x.to_mm, a.y.to_mm, a.z.to_mm], b: [b.x.to_mm, b.y.to_mm, b.z.to_mm], n: [n.x, n.y], o: recuo.to_mm }
        end
        pontas = contornos(trechos, prf)
        total = 0.0
        model.start_operation('planê.mob: rodapé', true)
        begin
          mat = model.materials["planê.mob · rodapé #{cor[0]}"] || model.materials.add("planê.mob · rodapé #{cor[0]}")
          mat.color = Sketchup::Color.new(*cor[1])
          tag = model.layers['planê.mob · rodapé'] || model.layers.add('planê.mob · rodapé')
          grupo = model.active_entities.add_group
          grupo.name = "Rodapé #{PERFIS[tipo]} #{alt.round} mm"
          trechos.each_with_index do |t, i|
            # cada trecho no seu grupo: as peças se encostam no canto sem grudar a geometria
            sub = grupo.entities.add_group
            sub.name = "Rodapé #{i + 1}"
            montar(sub.entities, pontas[i], prf, t)
            sub.layer = tag
            # comprimento real da peça (a linha mais comprida, já com os cantos)
            total += pontas[i][0].zip(pontas[i][1]).map { |q, w| Math.hypot(w[0] - q[0], w[1] - q[1]) }.max
          end
          grupo.material = mat
          grupo.layer = tag
          grupo.set_attribute(DICT, 'rodape', Util.json('perfil' => tipo, 'altura' => alt, 'espessura' => esp, 'metros' => (total / 1000).round(2)))
          model.commit_operation
        rescue StandardError => e
          model.abort_operation
          return { 'ok' => false, 'msg' => "Não foi possível fazer o rodapé: #{e.message}" }
        end
        barras = (total * 1.1 / 2400).ceil
        metros = format('%.2f', total / 1000).tr('.', ',')
        extra = puxados > 0 ? " #{puxados} trecho(s) estavam na face de fora da parede e foram puxados para dentro do ambiente." : ''
        { 'ok' => true, 'msg' => "Rodapé feito: #{metros} m em #{trechos.length} trecho(s) (#{barras} barra(s) de 2,40 m, com 10% de perda).#{extra}" }
      end

      # sólido de um trecho a partir dos dois contornos (faces montadas uma a uma, normais para fora)
      def montar(ents, pontas, prf, t)
        pa = pontas[0].map { |q| Geom::Point3d.new(Util.mm(q[0]), Util.mm(q[1]), Util.mm(q[2])) }
        pb = pontas[1].map { |q| Geom::Point3d.new(Util.mm(q[0]), Util.mm(q[1]), Util.mm(q[2])) }
        d = Geom::Vector3d.new(t[:b][0] - t[:a][0], t[:b][1] - t[:a][1], 0).normalize
        n = Geom::Vector3d.new(t[:n][0], t[:n][1], 0)
        por_fora = lambda do |pts, fora|
          f = begin
            ents.add_face(pts)
          rescue ArgumentError
            nil # face degenerada (pontos repetidos): segue sem ela
          end
          f.reverse! if f && f.normal.dot(fora) < 0
          f
        end
        por_fora.call(pa, d.reverse)
        por_fora.call(pb, d)
        m = prf.length
        m.times do |k|
          k2 = (k + 1) % m
          du = prf[k2][0] - prf[k][0]
          dv = prf[k2][1] - prf[k][1]
          fora = Geom::Vector3d.new(n.x * dv, n.y * dv, -du)
          por_fora.call([pa[k], pa[k2], pb[k2], pb[k]], fora)
        end
        # boleado: suaviza as faces da curva
        ents.grep(Sketchup::Edge).each do |e|
          next unless e.faces.length == 2
          e.soft = e.smooth = true if e.faces[0].normal.angle_between(e.faces[1].normal) < 12.degrees
        end
      end
    end
  end
end
