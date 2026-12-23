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
          avisar_selecao
          return
        end
        @dlg = UI::HtmlDialog.new(dialog_title: 'planê.mob · rodapé', preferences_key: 'ArqLais_Marce_Rodape', scrollable: true, resizable: false,
                                  width: 410, height: 820, style: UI::HtmlDialog::STYLE_UTILITY)
        @dlg.set_file(File.join(PASTA_UI, 'rodape.html'))
        @dlg.add_action_callback('aplicar') do |_c, j|
          r = aplicar(Sketchup.active_model, Util.ler_json(j) || {})
          @dlg.execute_script("rodapeFeito(#{Util.json(r)})")
          avisar_selecao
        end
        @dlg.add_action_callback('pronto') { |_c, j| guardar_estilo(Util.ler_json(j) || {}); avisar_selecao }
        @dlg.add_action_callback('estilo') { |_c, j| guardar_estilo(Util.ler_json(j) || {}) }
        @dlg.add_action_callback('clicar') do |_c, j|
          guardar_estilo(Util.ler_json(j) || {})
          colocar_clicando(Sketchup.active_model)
          @dlg.execute_script("rodapeFeito(#{Util.json('ok' => true, 'msg' => 'Clique nas arestas do pé da parede (pode ser dentro de grupos). Os cantos se ligam sozinhos; clique de novo num trecho para tirar. Esc termina.')})")
        end
        modelo = Sketchup.active_model
        @obs ||= Observador.new
        modelo.selection.add_observer(@obs)
        @dlg.set_on_closed do
          begin
            modelo.selection.remove_observer(@obs)
          rescue StandardError
            nil
          end
        end
        @dlg.show
      end

      # rodapé selecionado (ou nenhum): a janela carrega o modelo, a altura e o acabamento dele
      def avisar_selecao
        return unless @dlg && @dlg.visible?
        g = selecionado(Sketchup.active_model)
        d = g && dados(g)
        info = d ? { 'perfil' => d['perfil'], 'altura' => d['altura'], 'espessura' => d['espessura'], 'cor' => d['cor'],
                     'metros' => d['metros'], 'editavel' => d['trechos'].is_a?(Array), 'trechos' => (d['trechos'] || []).length } : nil
        @dlg.execute_script("rodapeSelecionado(#{Util.json(info)})")
      rescue StandardError
        nil
      end

      class Observador < (defined?(Sketchup::SelectionObserver) ? Sketchup::SelectionObserver : Object)
        def onSelectionBulkChange(_s); Rodape.avisar_selecao; end
        def onSelectionCleared(_s); Rodape.avisar_selecao; end
        def onSelectionAdded(_s, _e); Rodape.avisar_selecao; end
        def onSelectionRemoved(_s, _e); Rodape.avisar_selecao; end
      end

      def rodape?(e)
        (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e.valid? && !e.get_attribute(DICT, 'rodape').nil?
      end

      def dados(g)
        Util.ler_json(g.get_attribute(DICT, 'rodape')) || {}
      end

      # o rodapé selecionado, mesmo clicando num trecho dele ou com o grupo aberto para edição
      def selecionado(model)
        achado = model.selection.find { |e| rodape?(e) }
        return achado if achado
        model.selection.each do |e|
          next unless e.respond_to?(:parent)
          pai = e.parent
          next unless pai.is_a?(Sketchup::ComponentDefinition)
          g = pai.instances.find { |i| rodape?(i) }
          return g if g
        end
        caminho = model.respond_to?(:active_path) ? model.active_path : nil
        (caminho || []).reverse_each { |i| return i if rodape?(i) }
        nil
      rescue StandardError
        nil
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

      ESPESSURA_MAX = 350.mm # parede mais grossa que isso não é puxada (o raio achou outra coisa)

      # confere a espessura medida: o raio para o lado s precisa sair por dentro do material (bater no verso)
      # na mesma distância na maioria dos pontos conferidos (três ao longo do trecho, a 4 e a 15 cm do piso)
      def parede_mesmo?(model, a, b, s, dist)
        return false if dist.nil? || dist > ESPESSURA_MAX
        comp = a.distance(b)
        ts = comp > 60.mm ? [0.2, 0.5, 0.8] : [0.5]
        certos = 0
        ts.each do |t|
          q = Geom::Point3d.new(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z)
          [40.mm, 150.mm].each do |h|
            r = olhar(model, q.offset(Geom::Vector3d.new(0, 0, h)).offset(s, 1.mm), s)
            certos += 1 if r && r[:verso] && (r[:dist] - dist).abs < 3.mm
          end
        end
        # um ponto pode cair num encontro de paredes ou num vão: basta a maioria (4 de 6, ou os 2 do trecho curto)
        certos >= (ts.size == 1 ? 2 : 4)
      end

      # lado do ambiente (vetor) e recuo (polegadas) de um trecho
      # a e b no sistema do contexto aberto; para_piso leva desse sistema para o do piso (quando o piso
      # está dentro de outro grupo); parede_n = normal da parede no mesmo sistema
      def lado(model, a, b, piso, parede_n, inverter, para_piso = nil, olho = nil)
        dir = a.vector_to(b).normalize
        p = Geom::Vector3d.new(-dir.y, dir.x, 0)
        meio = Geom::Point3d.new((a.x + b.x) / 2, (a.y + b.y) / 2, a.z)
        alto = Geom::Vector3d.new(0, 0, 40.mm)
        olhos = [p, p.reverse].map { |s| olhar(model, meio.offset(alto).offset(s, 1.mm), s) }
        # só é parede quando o raio sai por dentro dela do mesmo jeito em vários pontos do trecho e em duas
        # alturas (cortina, painel solto, porta ou móvel atrás não contam: o rodapé não é puxado até eles)
        olhos = olhos.each_with_index.map { |h, k| h && h[:verso] && parede_mesmo?(model, a, b, k.zero? ? p : p.reverse, h[:dist]) ? h : (h && h.merge(verso: false)) }
        solido_h = olhos.map { |h| h && h[:verso] && h[:dist] <= ESPESSURA_MAX }
        # material em cima: um raio para cima, um pouco para cada lado, sai por dentro de um sólido
        # (parede, pilar, caixa) e bate no verso da face de cima, qualquer que seja a largura dele
        cima = Geom::Vector3d.new(0, 0, 1)
        solido_v = [p, p.reverse].map { |s| h = olhar(model, meio.offset(s, 3.mm).offset(Geom::Vector3d.new(0, 0, 2.mm)), cima); h && h[:verso] }
        solido = [0, 1].map { |k| solido_h[k] || solido_v[k] }
        # quem está olhando: o rodapé vai na face da parede que a câmera vê (ferramenta de clicar)
        camera = nil
        if olho
          v = Geom::Vector3d.new(olho.x - meio.x, olho.y - meio.y, 0)
          dz = (olho.z - meio.z).abs
          lh = v.length
          if lh > 1.mm && lh > 0.3 * dz
            dp = (v.x * p.x + v.y * p.y) / lh
            camera = dp > 0.12 ? 0 : (dp < -0.12 ? 1 : nil)
          end
        end
        no_piso = [p, p.reverse].map do |s|
          q = meio.offset(s, 5.mm)
          q = q.transform(para_piso) if para_piso
          piso && piso.classify_point(q) == Sketchup::Face::PointInside
        end
        n = nil
        recuo = 0
        conf = 0
        if camera
          conf = 4
          n = camera.zero? ? p : p.reverse
          k = 1 - camera
          # piso por baixo da parede: puxa até a face de dentro (só com a parede achada do lado de trás)
          recuo = olhos[k][:dist] + 1.mm if solido_h[k] && no_piso[k] && !no_piso[1 - k]
        elsif solido[0] != solido[1]
          conf = 3
          k = solido[0] ? 0 : 1
          if solido_h[k] && no_piso[k] && !no_piso[1 - k]
            # o piso passa por baixo da parede: a aresta está na face de fora; puxa para a face de dentro
            n = k.zero? ? p : p.reverse
            recuo = olhos[k][:dist] + 1.mm
          else
            n = k.zero? ? p.reverse : p
          end
        elsif no_piso[0] != no_piso[1]
          conf = 2
          n = no_piso[0] ? p : p.reverse
        elsif parede_n
          conf = 1
          w = Geom::Vector3d.new(parede_n.x, parede_n.y, 0)
          n = w.dot(p) >= 0 ? p : p.reverse
        else
          n = p
        end
        n = n.reverse if inverter
        recuo = 0 if inverter
        [n, recuo, conf]
      end

      # trechos que se encontram num vértice olham para o mesmo lado do canto: no canto de dentro os dois
      # apontam um para o outro, no de fora os dois para longe; em linha reta, para o mesmo lado.
      # Começa pelo trecho com mais certeza (parede achada pelo raio > piso > face da parede) e corrige os outros.
      def coerentes?(t1, t2, v)
        o1 = (chave(t1[:a]) == chave(v)) ? t1[:b] : t1[:a]
        o2 = (chave(t2[:a]) == chave(v)) ? t2[:b] : t2[:a]
        u1 = [o1[0] - v[0], o1[1] - v[1]]
        u2 = [o2[0] - v[0], o2[1] - v[1]]
        l1 = Math.hypot(*u1)
        l2 = Math.hypot(*u2)
        return true if l1 < 1e-6 || l2 < 1e-6
        u1 = u1.map { |x| x / l1 }
        u2 = u2.map { |x| x / l2 }
        if (u1[0] * u2[1] - u1[1] * u2[0]).abs < 0.05 # em linha
          return t1[:n][0] * t2[:n][0] + t1[:n][1] * t2[:n][1] > 0
        end
        d1 = t1[:n][0] * u2[0] + t1[:n][1] * u2[1]
        d2 = t2[:n][0] * u1[0] + t2[:n][1] * u1[1]
        (d1 > 0) == (d2 > 0)
      end

      def alinhar_lados(trechos)
        return trechos if trechos.length < 2
        viz = vizinhos(trechos)
        feito = {}
        trechos.each_index.sort_by { |i| -(trechos[i][:conf] || 0) }.each do |ini|
          next if feito[ini]
          feito[ini] = true
          fila = [ini]
          until fila.empty?
            i = fila.shift
            t = trechos[i]
            viz[i].each_with_index do |j, k|
              next if j.nil? || feito[j]
              feito[j] = true
              unless coerentes?(t, trechos[j], k.zero? ? t[:a] : t[:b])
                trechos[j][:n] = [-trechos[j][:n][0], -trechos[j][:n][1]]
                trechos[j][:o] = 0.0
              end
              fila << j
            end
          end
        end
        trechos
      end

      # ---------- colocar clicando ----------
      # A janela manda o estilo a cada mudança; a ferramenta usa o último.
      def estilo_atual
        @estilo || estilo({})
      end

      def guardar_estilo(op)
        @estilo = estilo(op)
        @inverter_clique = op['inverter'] ? true : false
      end

      def colocar_clicando(model)
        model.select_tool(Ferramenta.new(selecionado(model)))
      end

      # um clique numa aresta: acrescenta o trecho ao rodapé (ou tira, se ele já estava lá) e redesenha
      # tudo, para os cantos com os vizinhos fecharem. pk: pontas e piso no sistema do contexto aberto.
      def clicar(model, alvo, pk)
        alvo = nil if alvo && (!alvo.valid? || !dados(alvo)['trechos'].is_a?(Array))
        alvo ||= model.active_entities.find { |e| rodape?(e) && dados(e)['trechos'].is_a?(Array) }
        n, recuo, conf = lado(model, pk[:a], pk[:b], pk[:piso], pk[:parede_n], @inverter_clique, pk[:para_piso], pk[:olho])
        a = pk[:a]
        b = pk[:b]
        if alvo
          inv = alvo.transformation.inverse
          a = a.transform(inv)
          b = b.transform(inv)
          n = n.transform(inv)
        end
        novo = { a: [a.x.to_mm, a.y.to_mm, a.z.to_mm], b: [b.x.to_mm, b.y.to_mm, b.z.to_mm], n: [n.x, n.y], o: recuo.to_mm, conf: conf }
        antigos = alvo ? dados(alvo)['trechos'].map { |t| simbolos(t).merge(conf: 9) } : []
        id = ->(t) { [chave(t[:a]), chave(t[:b])].sort }
        tirou = antigos.any? { |t| id.call(t) == id.call(novo) }
        trechos = tirou ? antigos.reject { |t| id.call(t) == id.call(novo) } : antigos + [novo]
        # o trecho novo segue os que já estavam (eles já foram conferidos)
        alinhar_lados(trechos)
        trechos.each { |t| t.delete(:conf) }
        model.start_operation(tirou ? 'planê.mob: tirar trecho do rodapé' : 'planê.mob: rodapé', true)
        begin
          if trechos.empty?
            alvo.erase! if alvo
            grupo = nil
            total = 0
          else
            grupo = alvo || model.active_entities.add_group
            total = construir(model, grupo, trechos, estilo_atual, {})
          end
          model.commit_operation
        rescue StandardError => e
          model.abort_operation
          return [alvo, "Não foi possível: #{e.message}"]
        end
        [grupo, "#{tirou ? 'Trecho tirado' : 'Trecho colocado'} · rodapé com #{resumo(total)}"]
      end

      class Ferramenta
        AJUDA = 'Rodapé: clique nas arestas do pé da parede (ou no piso, perto da parede). Os cantos se ligam sozinhos. Clique de novo num trecho para tirar. Esc termina.'.freeze

        def initialize(alvo)
          @alvo = alvo
          @pk = nil
          @msg = nil
        end

        def activate
          Sketchup.status_text = AJUDA
        end

        def deactivate(view)
          view.invalidate
        end

        def resume(_view)
          Sketchup.status_text = @msg ? "#{@msg} · Esc termina" : AJUDA
        end

        def onCancel(_reason, _view)
          Sketchup.active_model.select_tool(nil)
        end

        def onReturn(_view)
          Sketchup.active_model.select_tool(nil)
        end

        def onMouseMove(_flags, x, y, view)
          @pk = Rodape.achar(view, x, y)
          view.tooltip = @pk ? 'clique para colocar o rodapé aqui' : ''
          view.invalidate
        end

        def onLButtonDown(_flags, _x, _y, view)
          return UI.beep unless @pk
          @alvo, @msg = Rodape.clicar(view.model, @alvo, @pk)
          Sketchup.status_text = "#{@msg} · Esc termina"
          Rodape.avisar_selecao
          view.invalidate
        end

        def getExtents
          bb = Geom::BoundingBox.new
          if @pk
            t = Sketchup.active_model.edit_transform
            bb.add(@pk[:a].transform(t), @pk[:b].transform(t))
          end
          bb
        end

        def draw(view)
          return unless @pk
          t = view.model.edit_transform
          a = @pk[:a].transform(t)
          b = @pk[:b].transform(t)
          view.line_stipple = ''
          view.line_width = 5
          view.drawing_color = Sketchup::Color.new(214, 179, 171)
          view.draw(GL_LINES, [a, b])
          view.line_width = 1.5
          view.drawing_color = Sketchup::Color.new(62, 75, 87)
          view.draw(GL_LINES, [a, b])
        end
      end

      # aresta horizontal debaixo do mouse, também dentro de grupos e componentes; no piso ou na parede,
      # a aresta dela mais perto do mouse. Devolve as pontas no sistema do contexto aberto.
      def achar(view, x, y)
        model = view.model
        para_ctx = model.edit_transform.inverse
        ph = view.pick_helper
        ph.do_pick(x, y, 10)
        ip = Sketchup::InputPoint.new
        ip.pick(view, x, y)
        mouse = ip.position
        candidatos = []
        ph.count.times do |i|
          caminho = ph.path_at(i) || []
          next if caminho.any? { |e| rodape?(e) }
          leaf = ph.leaf_at(i)
          tr = ph.transformation_at(i)
          candidatos << [leaf, tr]
        end
        aresta = candidatos.find { |l, _| l.is_a?(Sketchup::Edge) }
        escolha = nil
        if aresta
          e, tr = aresta
          escolha = [e, tr] if horizontal_mundo?(e, tr)
        end
        unless escolha
          face = candidatos.find { |l, _| l.is_a?(Sketchup::Face) }
          if face
            f, tr = face
            arestas = f.edges.select { |e| horizontal_mundo?(e, tr) }
            unless f.normal.transform(tr).z.abs > 0.9 # parede: só as de baixo
              zmin = arestas.map { |e| e.start.position.transform(tr).z }.min
              arestas = arestas.select { |e| (e.start.position.transform(tr).z - zmin).abs < 1.mm } if zmin
            end
            perto = arestas.min_by { |e| dist_seg(mouse, e.start.position.transform(tr), e.end.position.transform(tr)) }
            escolha = [perto, tr] if perto
          end
        end
        return nil unless escolha
        e, tr = escolha
        a = e.start.position.transform(tr).transform(para_ctx)
        b = e.end.position.transform(tr).transform(para_ctx)
        piso = e.faces.select { |fc| fc.normal.transform(tr).z.abs > 0.9 }
        paredes = e.faces.select { |fc| fc.normal.transform(tr).z.abs < 0.2 }
        {
          a: a, b: b, olho: view.camera.eye.transform(para_ctx),
          piso: piso.length == 1 ? piso.first : nil,
          para_piso: tr.inverse * model.edit_transform,
          parede_n: paredes.length == 1 ? paredes.first.normal.transform(tr).transform(para_ctx) : nil
        }
      rescue StandardError
        nil
      end

      def horizontal_mundo?(e, tr)
        a = e.start.position.transform(tr)
        b = e.end.position.transform(tr)
        a.distance(b) > 1.mm && (a.z - b.z).abs < 0.5.mm
      end

      def dist_seg(p, a, b)
        ab = a.vector_to(b)
        l2 = ab.dot(ab)
        return p.distance(a) if l2 < 1e-12
        t = [[a.vector_to(p).dot(ab) / l2, 0].max, 1].min
        p.distance(Geom::Point3d.new(a.x + ab.x * t, a.y + ab.y * t, a.z + ab.z * t))
      end

      def estilo(op)
        {
          'perfil' => PERFIS.key?(op['perfil']) ? op['perfil'] : 'reto',
          'altura' => [[op['altura'].to_f, 30].max, 400].min,
          'espessura' => [[op['espessura'].to_f, 8].max, 40].min,
          'cor' => CORES.key?(op['cor']) ? op['cor'] : 'branco'
        }
      end

      # Um rodapé = um grupo só, numa etiqueta só. Os trechos ficam guardados nele (pontas, lado e recuo),
      # então dá para trocar modelo, altura, espessura e acabamento depois, e acrescentar trechos novos:
      # os cantos com os trechos que já estavam lá fecham também.
      def aplicar(model, op)
        es = estilo(op)
        pares = arestas_selecionadas(model)
        alvo = selecionado(model)
        if pares.empty?
          return { 'ok' => false, 'msg' => 'Selecione o piso (face), as arestas do piso ou as paredes onde vai o rodapé. Para editar, selecione o rodapé.' } unless alvo
          antigos = dados(alvo)['trechos']
          return { 'ok' => false, 'msg' => 'Este rodapé foi feito numa versão anterior e não guarda os trechos. Apague e faça de novo para poder editar.' } unless antigos.is_a?(Array)
          lista = antigos.map { |t| simbolos(t) }
          lista = lista.map { |t| t.merge(n: [-t[:n][0], -t[:n][1]], o: 0.0) } if op['inverter']
          model.start_operation('planê.mob: editar rodapé', true)
          begin
            total = construir(model, alvo, lista, es, op)
            model.commit_operation
          rescue StandardError => e
            model.abort_operation
            return { 'ok' => false, 'msg' => "Não foi possível atualizar o rodapé: #{e.message}" }
          end
          return { 'ok' => true, 'msg' => "Rodapé atualizado#{op['inverter'] ? ' (lado invertido)' : ''}: #{resumo(total)}.", 'desmarcar' => true }
        end
        # junta no rodapé selecionado ou, com juntar ligado, no rodapé que já existe aqui
        alvo ||= model.active_entities.find { |e| rodape?(e) && dados(e)['trechos'].is_a?(Array) } if op['juntar'] != false
        alvo = nil if alvo && !dados(alvo)['trechos'].is_a?(Array)
        inv = alvo ? alvo.transformation.inverse : nil
        # tudo calculado antes de criar qualquer coisa (o raio não pode bater no rodapé novo)
        puxados = 0
        novos = pares.map do |e, piso, parede|
          n, recuo, conf = lado(model, e.start.position, e.end.position, piso, parede && parede.normal, op['inverter'])
          a = e.start.position
          b = e.end.position
          if inv
            a = a.transform(inv)
            b = b.transform(inv)
            n = n.transform(inv)
          end
          { a: [a.x.to_mm, a.y.to_mm, a.z.to_mm], b: [b.x.to_mm, b.y.to_mm, b.z.to_mm], n: [n.x, n.y], o: recuo.to_mm, conf: conf }
        end
        # trechos ligados precisam olhar para o mesmo lado: quem tem menos certeza segue o vizinho
        alinhar_lados(novos)
        puxados = novos.count { |t| t[:o] > 0 }
        novos.each { |t| t.delete(:conf) }
        trechos = juntar_trechos(alvo ? dados(alvo)['trechos'].map { |t| simbolos(t) } : [], novos)
        model.start_operation(alvo ? 'planê.mob: acrescentar rodapé' : 'planê.mob: rodapé', true)
        begin
          grupo = alvo || model.active_entities.add_group
          total = construir(model, grupo, trechos, es, op)
          model.commit_operation
        rescue StandardError => e
          model.abort_operation
          return { 'ok' => false, 'msg' => "Não foi possível fazer o rodapé: #{e.message}" }
        end
        model.selection.clear
        model.selection.add(grupo)
        extra = puxados > 0 ? " #{puxados} trecho(s) estavam na face de fora da parede e foram puxados para dentro do ambiente." : ''
        { 'ok' => true, 'msg' => "#{alvo ? 'Trechos acrescentados ao rodapé' : 'Rodapé feito'}: #{resumo(total)}.#{extra}" }
      end

      def resumo(total)
        barras = (total * 1.1 / 2400).ceil
        "#{format('%.2f', total / 1000).tr('.', ',')} m (#{barras} barra(s) de 2,40 m, com 10% de perda)"
      end

      def simbolos(t)
        { a: t['a'] || t[:a], b: t['b'] || t[:b], n: t['n'] || t[:n], o: (t['o'] || t[:o]).to_f }
      end

      # o trecho novo na mesma aresta substitui o antigo (refazer um lado sem duplicar)
      def juntar_trechos(antigos, novos)
        id = ->(t) { [chave(t[:a]), chave(t[:b])].sort }
        ja = novos.map { |t| id.call(t) }
        antigos.reject { |t| ja.include?(id.call(t)) } + novos
      end

      # (re)desenha o grupo inteiro com o estilo: cada trecho num grupo dentro dele (as peças se
      # encostam no canto sem grudar a geometria); cor e etiqueta ficam no grupo de fora
      def construir(model, grupo, trechos, es, op)
        prf = anti_horario(perfil(es['perfil'], es['altura'], es['espessura']))
        pontas = contornos(trechos, prf)
        cor = CORES[es['cor']]
        tag = model.layers['planê.mob · rodapé'] || model.layers.add('planê.mob · rodapé')
        antes = dados(grupo)
        grupo.entities.clear!
        total = 0.0
        trechos.each_with_index do |t, i|
          sub = grupo.entities.add_group
          sub.name = "Trecho #{i + 1}"
          montar(sub.entities, pontas[i], prf, t)
          # comprimento real da peça (a linha mais comprida, já com os cantos)
          total += pontas[i][0].zip(pontas[i][1]).map { |q, w| Math.hypot(w[0] - q[0], w[1] - q[1]) }.max
        end
        # acabamento: troca quando muda na janela; se você pintou o grupo com outro material, ele fica
        nossa = grupo.material.nil? || grupo.material.name.to_s.start_with?('planê.mob · rodapé')
        if nossa || antes['cor'] != es['cor'] || op['forcarCor']
          mat = model.materials["planê.mob · rodapé #{cor[0]}"] || model.materials.add("planê.mob · rodapé #{cor[0]}")
          mat.color = Sketchup::Color.new(*cor[1])
          grupo.material = mat
        end
        grupo.layer = tag
        grupo.name = "Rodapé #{PERFIS[es['perfil']]} #{es['altura'].round} mm"
        grupo.set_attribute(DICT, 'rodape', Util.json(es.merge('metros' => (total / 1000).round(2),
                                                               'trechos' => trechos.map { |t| { 'a' => t[:a], 'b' => t[:b], 'n' => t[:n], 'o' => t[:o] } })))
        total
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
