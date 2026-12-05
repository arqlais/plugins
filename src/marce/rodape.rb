# planê.mob — rodapé de parede (fora da marcenaria): escolhe o perfil e passa em volta do piso
#
# Selecione o piso (face) para correr o rodapé em todo o contorno, ou só as arestas do piso onde
# ele vai (deixe de fora os vãos de porta). O perfil fica do lado de dentro do ambiente.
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
                                  width: 400, height: 640, style: UI::HtmlDialog::STYLE_UTILITY)
        @dlg.set_file(File.join(PASTA_UI, 'rodape.html'))
        @dlg.add_action_callback('aplicar') do |_c, j|
          r = aplicar(Sketchup.active_model, Util.ler_json(j) || {})
          @dlg.execute_script("rodapeFeito(#{Util.json(r)})")
        end
        @dlg.show
      end

      # arestas do piso a usar e, para cada uma, a face do piso (dá o lado de dentro)
      def arestas_selecionadas(model)
        sel = model.selection.to_a
        faces = sel.grep(Sketchup::Face).select { |f| f.normal.z.abs > 0.9 }
        pares = []
        faces.each { |f| f.outer_loop.edges.each { |e| pares << [e, f] } }
        sel.grep(Sketchup::Edge).each do |e|
          next if pares.any? { |p| p[0] == e }
          f = e.faces.find { |fc| fc.normal.z.abs > 0.9 }
          pares << [e, f] if f && (e.line[1].z.abs < 0.01)
        end
        pares
      end

      def aplicar(model, op)
        pares = arestas_selecionadas(model)
        return { 'ok' => false, 'msg' => 'Selecione o piso (face) ou as arestas do piso onde vai o rodapé.' } if pares.empty?
        alt = [[op['altura'].to_f, 30].max, 400].min
        esp = [[op['espessura'].to_f, 8].max, 40].min
        tipo = PERFIS.key?(op['perfil']) ? op['perfil'] : 'reto'
        cor = CORES[op['cor']] || CORES['branco']
        prf = perfil(tipo, alt, esp)
        total = 0.0
        model.start_operation('planê.mob: rodapé', true)
        begin
          mat = model.materials["planê.mob · rodapé #{cor[0]}"] || model.materials.add("planê.mob · rodapé #{cor[0]}")
          mat.color = Sketchup::Color.new(*cor[1])
          tag = model.layers['planê.mob · rodapé'] || model.layers.add('planê.mob · rodapé')
          grupo = model.active_entities.add_group
          grupo.name = "Rodapé #{PERFIS[tipo]} #{alt.round} mm"
          usos = Hash.new(0)
          pares.each { |e, _| usos[e.start] += 1; usos[e.end] += 1 }
          pares.each do |e, f|
            a = e.start.position
            b = e.end.position
            # onde encontra outro trecho (canto), prolonga a espessura: o canto fecha sem fresta
            ext_a = usos[e.start] > 1 ? Util.mm(esp) : 0
            ext_b = usos[e.end] > 1 ? Util.mm(esp) : 0
            dir = a.vector_to(b)
            next if dir.length < 1.mm
            dir.normalize!
            # lado de dentro: perpendicular à aresta, apontando para o meio do piso
            dentro = Geom::Vector3d.new(-dir.y, dir.x, 0)
            meio = Geom::Point3d.new((a.x + b.x) / 2, (a.y + b.y) / 2, a.z)
            dentro.reverse! unless f && f.classify_point(meio.offset(dentro, 5.mm)) == Sketchup::Face::PointInside
            a = a.offset(dir, -ext_a) if ext_a > 0
            b = b.offset(dir, ext_b) if ext_b > 0
            sobe = Geom::Vector3d.new(0, 0, 1)
            # trecho reto extrudado ao longo da aresta (cantos encontram em meia-esquadria pelo prolongamento)
            ents = grupo.entities
            pts = prf.map { |q| a.offset(dentro, Util.mm(q[0])).offset(sobe, Util.mm(q[1])) }
            face = ents.add_face(pts)
            next unless face
            face.reverse! if face.normal.dot(dir) < 0
            face.pushpull(a.distance(b))
            total += e.length.to_mm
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
        { 'ok' => true, 'msg' => "Rodapé feito: #{metros} m (#{barras} barra(s) de 2,40 m, com 10% de perda)." }
      end
    end
  end
end
