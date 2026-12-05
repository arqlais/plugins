# planê.mob — construção do móvel no modelo
#
# Recebe as peças calculadas pelo motor (ui/engine.js) e cria:
#  - um grupo principal com a transformação da âncora (volume);
#  - um subgrupo por conjunto móvel (porta, gaveta, aramado), aninhados
#    quando há "pai" (gaveta interna dentro do gavetão);
#  - cada peça como componente (definições reaproveitadas), com material,
#    etiqueta (tag) e atributos de corte (compatível com OpenCutList).
module ArqLais
  module Marce
    module Construtor
      module_function

      # dados: hash vindo do JS ({ 'spec', 'modelo' => { 'pecas', 'conjuntos', ... }, 'lista' })
      # alvo: { grupo: existente } ou { ancora: {...}, volume: entidade }
      # operacao: false quando quem chama já abriu a operação (ex.: autoteste, que desfaz tudo no fim)
      def gerar(model, dados, alvo, operacao: true)
        spec = dados['spec']
        pecas = dados.dig('modelo', 'pecas') || []
        conjuntos = dados.dig('modelo', 'conjuntos') || []
        raise 'Nenhuma peça para gerar.' if pecas.empty?

        iniciou = false
        if operacao
          model.start_operation('planê.mob: gerar móvel', true)
          iniciou = true
        end
        grupo = alvo[:grupo]
        defs_antigas = []
        if grupo && grupo.valid?
          # móvel que virou componente e foi copiado: editar mexe só nesta cópia
          grupo.make_unique if grupo.respond_to?(:make_unique)
          defs_antigas = definicoes_usadas(Util.entidades_de(grupo))
          Util.entidades_de(grupo).clear!
          # limpa já as definições que saíram de uso: as novas reaproveitam o nome (sem "#1")
          limpar_definicoes(model, defs_antigas)
        else
          t = alvo[:ancora] ? Volume.transformacao(alvo[:ancora]) : Geom::Transformation.new
          if alvo[:ancora].nil? && spec['base'] && spec['base']['tipo'] == 'suspenso'
            t = Geom::Transformation.translation([0, 0, Util.mm(spec['elevacao'])])
          end
          grupo = model.entities.add_group
          grupo.transformation = t
          esconder_volume(model, alvo[:volume], grupo) if alvo[:volume]
        end
        grupo.name = spec['nome'].to_s

        ents = Util.entidades_de(grupo)
        cache_mat = {}
        cache_tag = {}
        cache_def = {}

        # conjuntos (pais antes dos filhos)
        grupos_conj = {}
        pendentes = conjuntos.dup
        guarda = 0
        until pendentes.empty? || guarda > 20
          guarda += 1
          pendentes.reject! do |c|
            pai = c['pai']
            next false if pai && !grupos_conj.key?(pai)
            destino = pai ? grupos_conj[pai].entities : ents
            g = destino.add_group
            g.name = c['nome'].to_s
            g.set_attribute(DICT, 'mov_tipo', c['tipo'])
            g.set_attribute(DICT, 'mov_eixo', c['eixo']) if c['eixo']
            g.set_attribute(DICT, 'mov_angulo', c['angulo'].to_f)
            g.set_attribute(DICT, 'mov_curso', c['curso'].to_f)
            g.set_attribute(DICT, 'mov_id', c['id'].to_s)
            g.set_attribute(DICT, 'mov_requer', c['requer'].to_s) if c['requer']
            g.set_attribute(DICT, 'mov_segue', true) if c['segue']
            if c['pivot']
              g.set_attribute(DICT, 'mov_pivot', [c['pivot']['x'].to_f, c['pivot']['y'].to_f, c['pivot']['z'].to_f])
            end
            g.set_attribute(DICT, 'base', Geom::Transformation.new.to_a)
            g.layer = Materiais.tag(model, c['tipo'] == 'giro' ? 'frente' : 'gaveta', cache_tag)
            grupos_conj[c['id']] = g
            true
          end
        end

        erros = 0
        pecas.each do |p|
          destino = p['conj'] && grupos_conj[p['conj']] ? grupos_conj[p['conj']].entities : ents
          begin
            criar_peca(model, spec, destino, p, cache_def, cache_mat, cache_tag, grupos_conj, ents)
          rescue StandardError => e
            erros += 1
            puts "planê.mob: falha na peça #{p['nome']}: #{e.message}"
          end
        end

        raise "Nenhuma peça pôde ser desenhada (#{erros} erros). Veja o Console Ruby." if erros >= pecas.length

        grupo.set_attribute(DICT, 'versao', VERSAO)
        grupo.set_attribute(DICT, 'spec', Util.json(spec))
        grupo.set_attribute(DICT, 'resumo', Util.json(dados.dig('modelo', 'resumo') || {}))
        grupo.set_attribute(DICT, 'lista', Util.json(dados['lista'] || []))
        grupo.set_attribute(DICT, 'gerado_em', Time.now.strftime('%d/%m/%Y %H:%M'))
        limpar_definicoes(model, defs_antigas)
        model.commit_operation if iniciou
        [grupo, erros]
      rescue StandardError => e
        model.abort_operation if iniciou
        raise e
      end

      # definições de peças usadas dentro de um móvel (para limpar ao regenerar)
      def definicoes_usadas(ents, acc = [])
        ents.each do |e|
          if e.is_a?(Sketchup::ComponentInstance)
            acc << e.definition unless acc.include?(e.definition)
          elsif e.is_a?(Sketchup::Group)
            definicoes_usadas(e.entities, acc)
          end
        end
        acc
      end

      # remove as definições antigas que ficaram sem uso (o arquivo não incha a cada edição)
      def limpar_definicoes(model, defs)
        defs.each do |d|
          next unless d.valid? && d.instances.empty?
          next unless d.get_attribute(DICT, 'gerada') || d.get_attribute(DICT, 'corte') || d.name =~ /\A(Dobradiça|Corrediça|Puxador|Perfil|Pé|Tubo|Cesto|Grade|Quadro|Montante|Espelho|Pedra)/
          model.definitions.remove(d) if model.definitions.respond_to?(:remove)
        end
      rescue StandardError => e
        puts "planê.mob: não foi possível limpar definições antigas: #{e.message}"
      end

      def esconder_volume(model, volume, grupo)
        return unless volume && volume.valid?
        tag = model.layers['planê.mob · volumes'] || model.layers.add('planê.mob · volumes')
        volume.layer = tag
        volume.hidden = true
        grupo.set_attribute(DICT, 'volume_pid', volume.persistent_id) if volume.respond_to?(:persistent_id)
      end

      def chave_def(p)
        forma = p['forma'] ? p['forma']['pts'].flatten.map { |v| v.to_f.round(1) }.join(',') : ''
        furo = p['furo'] ? [p['furo']['eixo'], p['furo']['x'], p['furo']['y'], p['furo']['z'], p['furo']['d']].join(',') : ''
        # frente com veio: cada uma com o veio na posição real (contínuo entre portas e gavetas)
        furo += "|veio#{p['x'].to_f.round}:#{p['z'].to_f.round}" if veio_continuo?(p)
        furo += '|tampo' + p['recortesTampo'].map { |rc| rc['pts'].flatten.join(',') }.join(';').hash.to_s if p['recortesTampo'].is_a?(Array)
        furo += '|reb' + p['rebaixos'].map { |rc| rc['pts'].flatten.join(',') }.join(';').hash.to_s if p['rebaixos'].is_a?(Array)
        furo += '|rec' + p['recortes'].map { |rc| rc['pts'].flatten.map { |v| v.to_f.round(1) }.join(',') }.join(';').hash.to_s if p['recortes'].is_a?(Array)
        furo += '|furos' + p['furos'].values_at('formato', 'tam', 'passo', 'x0', 'z0', 'nx', 'nz').join(',') if p['furos'].is_a?(Hash)
        [p['nome'], p['dx'].to_f.round(1), p['dy'].to_f.round(1), p['dz'].to_f.round(1), p['mat'], forma.hash, furo].join('|')
      end

      def nome_def(p)
        c = p['corte']
        dims = c ? "#{c['c'].round}×#{c['l'].round}×#{c['e'].round}" : "#{p['dx'].to_f.round}×#{p['dy'].to_f.round}×#{p['dz'].to_f.round}"
        "#{p['nome']} #{dims}"
      end

      def criar_peca(model, spec, destino, p, cache_def, cache_mat, cache_tag, grupos = nil, raiz = nil)
        dx = p['dx'].to_f
        dy = p['dy'].to_f
        dz = p['dz'].to_f
        return if dx <= 0.05 || dy <= 0.05 || dz <= 0.05
        # desenho da planê.mob que só entra se o bloco do fabricante não puder ser usado
        return if p['trocaPorBib'] && Biblioteca.dobradica_ok?(model, p['trocaPorBib'])
        if p['biblio']
          # ferragem da minha biblioteca (.skp): mantém o material do fabricante
          inst = Biblioteca.colocar(model, destino, p, grupos, raiz)
          if inst
            inst.name = p['nome'].to_s
            inst.layer = Materiais.tag(model, p['grupo'], cache_tag)
            inst.set_attribute(DICT, 'peca', p['nome'].to_s)
            return inst
          end
        end
        k = chave_def(p)
        defi = cache_def[k]
        nova_def = defi.nil?
        unless defi
          defi = model.definitions.add(nome_def(p))
          defi.set_attribute(DICT, 'gerada', true) # da planê.mob: pode ser limpa quando sair de uso
          begin
            desenhar(defi.entities, p, dx, dy, dz)
            furar(defi.entities, p) if p['furo']
            furar_grade(defi.entities, p) if p['furos'].is_a?(Hash)
            recortar(defi.entities, p) if p['recortes'].is_a?(Array)
            rebaixar(defi.entities, p) if p['rebaixos'].is_a?(Array)
            recortar_tampo(defi.entities, p) if p['recortesTampo'].is_a?(Array)
          rescue StandardError
            model.definitions.remove(defi) if model.definitions.respond_to?(:remove)
            raise
          end
          if p['corte']
            defi.set_attribute(DICT, 'corte', [p['corte']['c'], p['corte']['l'], p['corte']['e']])
          end
          cache_def[k] = defi
        end
        tr = Geom::Transformation.translation([Util.mm(p['x']), Util.mm(p['y']), Util.mm(p['z'])])
        inst = destino.add_instance(defi, tr)
        inst.name = p['nome'].to_s
        inst.material = Materiais.para(model, spec, p['mat'], cache_mat)
        pintar_veio(defi, inst.material, p) if nova_def && veio_continuo?(p) && inst.material && inst.material.texture
        inst.layer = Materiais.tag(model, p['grupo'], cache_tag)
        inst.set_attribute(DICT, 'peca', p['nome'].to_s)
        inst.set_attribute(DICT, 'obs', p['obs'].to_s) unless p['obs'].to_s.empty?
        if p['corte']
          inst.set_attribute(DICT, 'fita', [p['fitaC'].to_i, p['fitaL'].to_i])
        end
        inst
      end

      # Desenha a peça na origem da definição
      def desenhar(ents, p, dx, dy, dz)
        forma = p['forma']
        if forma && forma['plano'] == 'yz'
          pts = forma['pts'].map { |q| Geom::Point3d.new(0, Util.mm(q[0]), Util.mm(q[1])) }
          extrudar(ents, pts, Geom::Vector3d.new(1, 0, 0), Util.mm(dx))
        elsif forma && forma['plano'] == 'xy'
          pts = forma['pts'].map { |q| Geom::Point3d.new(Util.mm(q[0]), Util.mm(q[1]), 0) }
          extrudar(ents, pts, Geom::Vector3d.new(0, 0, 1), Util.mm(dz))
        elsif forma && forma['plano'] == 'xz'
          pts = forma['pts'].map { |q| Geom::Point3d.new(Util.mm(q[0]), 0, Util.mm(q[1])) }
          extrudar(ents, pts, Geom::Vector3d.new(0, 1, 0), Util.mm(dy))
        else
          pts = [[0, 0, 0], [dx, 0, 0], [dx, dy, 0], [0, dy, 0]].map { |q| Geom::Point3d.new(Util.mm(q[0]), Util.mm(q[1]), 0) }
          extrudar(ents, pts, Geom::Vector3d.new(0, 0, 1), Util.mm(dz))
        end
      end

      def veio_continuo?(p)
        p['grupo'] == 'frente' && %w[frente frente2].include?(p['mat']) && p['veio'] && p['corte']
      end

      # Pinta a face da frente com o veio na posição que ela ocupa no móvel: as frentes parecem cortadas
      # da mesma chapa, sem o desenho repetido em cada porta. Se não der, fica a pintura normal.
      def pintar_veio(defi, mat, p)
        w = mat.texture.width.to_f
        h = mat.texture.height.to_f
        return if w <= 0 || h <= 0
        x0 = Util.mm(p['x']).to_f
        z0 = Util.mm(p['z']).to_f
        passo = Util.mm(100).to_f
        defi.entities.grep(Sketchup::Face).each do |f|
          next unless f.normal.y < -0.9 # a face que olha para a frente
          y = f.vertices.first.position.y
          pts = [[0, 0], [passo, 0], [0, passo]].flat_map do |dx, dz|
            [Geom::Point3d.new(dx, y, dz), Geom::Point3d.new((x0 + dx) / w, (z0 + dz) / h, 0)]
          end
          f.position_material(mat, pts, true)
        end
      rescue StandardError => e
        puts "planê.mob: veio contínuo não aplicado em #{p['nome']}: #{e.message}"
      end

      # furo redondo atravessando uma chapa em pé no eixo y (ex.: fundo da cuba, para o sifão).
      # Se não der certo, a chapa fica inteira (o furo também está escrito na observação da peça).
      def furar(ents, p)
        f = p['furo']
        r = Util.mm(f['d'].to_f / 2)
        if f['eixo'] == 'z' # chapa deitada (ex.: topo, para o duto da coifa): furo de cima para baixo
          centro = Geom::Point3d.new(Util.mm(f['x']), Util.mm(f['y']), Util.mm(p['dz']))
          arestas = ents.add_circle(centro, Geom::Vector3d.new(0, 0, 1), r, 32)
          disco = arestas.first.faces.min_by(&:area)
          disco.pushpull(-Util.mm(p['dz'])) if disco && disco.area < r * r * 3.3
          return
        end
        centro = Geom::Point3d.new(Util.mm(f['x']), 0, Util.mm(f['z']))
        arestas = ents.add_circle(centro, Geom::Vector3d.new(0, -1, 0), r, 32)
        disco = arestas.first.faces.min_by(&:area)
        disco.pushpull(-Util.mm(p['dy'])) if disco && disco.area < r * r * 3.3
      rescue StandardError => e
        puts "planê.mob: furo não desenhado em #{p['nome']}: #{e.message}"
      end

      # muxarabi em chapa furada: grade de furos quadrados ou redondos atravessando a chapa em pé (eixo y).
      # Muitos furos pesam no modelo: acima de 300 por chapa ela fica lisa e os furos seguem descritos na observação.
      MAX_FUROS = 300 unless const_defined?(:MAX_FUROS) # mais que isso trava o SketchUp ao gerar
      def furar_grade(ents, p)
        g = p['furos']
        nx = g['nx'].to_i
        nz = g['nz'].to_i
        return if nx < 1 || nz < 1
        if nx * nz > MAX_FUROS
          puts "planê.mob: #{nx * nz} furos em #{p['nome']}: chapa desenhada lisa (furos na observação)"
          return
        end
        tam = g['tam'].to_f
        passo = g['passo'].to_f
        esp = Util.mm(p['dy'].to_f)
        redondo = g['formato'] == 'redondo'
        oblongo = g['formato'] == 'oblongo'
        tw = (g['tamW'] || tam).to_f
        nx.times do |i|
          nz.times do |k|
            x = g['x0'].to_f + i * passo
            z = g['z0'].to_f + k * passo
            face = if oblongo
                     r = tam / 2
                     pts = []
                     9.times { |q| a = -Math::PI / 2 + Math::PI * q / 8; pts << [x + tw - r + Math.cos(a) * r, z + r + Math.sin(a) * r] }
                     9.times { |q| a = Math::PI / 2 + Math::PI * q / 8; pts << [x + r + Math.cos(a) * r, z + r + Math.sin(a) * r] }
                     ents.add_face(pts.map { |q| Geom::Point3d.new(Util.mm(q[0]), 0, Util.mm(q[1])) })
                   elsif redondo
                     arestas = ents.add_circle(Geom::Point3d.new(Util.mm(x + tam / 2), 0, Util.mm(z + tam / 2)), Geom::Vector3d.new(0, -1, 0), Util.mm(tam / 2), 16)
                     arestas.first.faces.min_by(&:area)
                   else
                     ents.add_face([[x, 0, z], [x + tam, 0, z], [x + tam, 0, z + tam], [x, 0, z + tam]].map { |q| Geom::Point3d.new(Util.mm(q[0]), 0, Util.mm(q[2])) })
                   end
            next unless face
            face.reverse! if face.normal.y < 0 # empurra para dentro da chapa (+y): atravessa e vira furo
            face.pushpull(esp)
          end
        end
      rescue StandardError => e
        puts "planê.mob: furos do muxarabi não desenhados em #{p['nome']}: #{e.message}"
      end

      # puxador usinado: recorte (polígono no plano da frente) atravessando a chapa em pé (eixo y)
      def recortar(ents, p)
        esp = Util.mm(p['dy'].to_f)
        p['recortes'].each do |rc|
          pts = rc['pts'].map { |q| Geom::Point3d.new(Util.mm(q[0].to_f), 0, Util.mm(q[1].to_f)) }
          pts = pts.each_with_object([]) { |q, acc| acc << q unless acc.last && acc.last.distance(q) < 0.01.mm }
          pts.pop if pts.length > 2 && pts.first.distance(pts.last) < 0.01.mm
          next if pts.length < 3
          face = ents.add_face(pts)
          next unless face
          face.reverse! if face.normal.y < 0
          face.pushpull(esp)
        end
      rescue StandardError => e
        puts "planê.mob: recorte do puxador não desenhado em #{p['nome']}: #{e.message}"
      end

      # marmoraria: recortes da cuba, cooktop, torneira e acessórios atravessando a pedra (de cima para baixo)
      def recortar_tampo(ents, p)
        alt = Util.mm(p['dz'].to_f)
        p['recortesTampo'].each do |rc|
          pts = rc['pts'].map { |q| Geom::Point3d.new(Util.mm(q[0].to_f), Util.mm(q[1].to_f), alt) }
          pts = pts.each_with_object([]) { |q, acc| acc << q unless acc.last && acc.last.distance(q) < 0.01.mm }
          next if pts.length < 3
          face = ents.add_face(pts)
          next unless face
          face.reverse! if face.normal.z > 0
          face.pushpull(alt)
        end
      rescue StandardError => e
        puts "planê.mob: recorte da pedra não desenhado: #{e.message}"
      end

      # folha almofadada: rebaixo (sem atravessar) na face da frente
      def rebaixar(ents, p)
        p['rebaixos'].each do |rb|
          pts = rb['pts'].map { |q| Geom::Point3d.new(Util.mm(q[0].to_f), 0, Util.mm(q[1].to_f)) }
          face = ents.add_face(pts)
          next unless face
          face.reverse! if face.normal.y < 0
          face.pushpull(Util.mm(rb['prof'].to_f))
        end
      rescue StandardError => e
        puts "planê.mob: rebaixo não desenhado em #{p['nome']}: #{e.message}"
      end

      def extrudar(ents, pts, eixo, distancia)
        limpos = []
        pts.each { |q| limpos << q if limpos.empty? || limpos.last.distance(q) > 0.01.mm }
        limpos.pop if limpos.length > 2 && limpos.first.distance(limpos.last) <= 0.01.mm
        raise 'perfil degenerado' if limpos.length < 3
        face = ents.add_face(limpos)
        raise 'face não criada' unless face
        face.reverse! if face.normal.dot(eixo) < 0
        face.pushpull(distancia)
      end
    end
  end
end
