# planê.mob · ferramentas — ripado na parede (ou forro, porta, painel), com fundo opcional.
# Leve: cada comprimento de ripa vira UM componente e as ripas são cópias dele.
module ArqLais
  module Marce
    module Kit
      module Ripado
        B = Base
        G = Geom2
        MAX_RIPAS = 4000
        CORES = {
          'freijo' => ['freijó', 'B88A62'], 'carvalho' => ['carvalho', 'C9A47E'], 'nogueira' => ['nogueira', '7A5A43'],
          'branco' => ['branco', 'F2EFE9'], 'preto' => ['preto', '2B2B2B'], 'grafite' => ['grafite', '3E4B57']
        }.freeze

        module_function

        def handle(acao, p)
          case acao
          when 'build'
            faces = faces_da_selecao
            return B.erro('Selecione a face (parede, forro, porta) onde vai o ripado, ou use "clicar na face".') if faces.empty?
            fazer(superficie(faces), p)
          when 'pick'
            Sketchup.active_model.select_tool(
              Pickers::FacePicker.new('Ripado: clique na face onde vão as ripas') do |face, tr, _pt|
                Sketchup.active_model.select_tool(nil)
                res = begin
                  # a face clicada leva junto a superfície curva inteira (o segmento sozinho é mais estreito que a ripa)
                  fazer(superficie([[face, tr]]), p)
                rescue StandardError => e
                  B.erro("Não foi possível: #{e.message}")
                end
                Kit.avisar('ripado', res)
              end
            )
            B.ok('Clique na face onde vai o ripado (pode ser dentro de um grupo). Esc cancela.', 'clicando' => true)
          else
            B.erro('Ação desconhecida.')
          end
        end

        def cor(chave, padrao)
          CORES[chave.to_s] || CORES[padrao]
        end

        def fazer(faces, p)
          larg = B.cm([B.num(p['larg'], 4), 0.5].max)
          vao = B.cm([B.num(p['vao'], 2), 0].max)
          prof = B.cm([B.num(p['prof'], 2), 0.3].max)
          recuo = B.cm([B.num(p['recuo'], 0), 0].max)
          vertical = p['sentido'] != 'horizontal'
          fundo = B.lig?(p['fundo'])
          fesp = fundo ? B.cm([B.num(p['fundo_esp'], 1.5), 0.1].max) : 0
          # faces de uma mesma superfície curva (cilindro, parede curva em segmentos) viram UMA faixa: as ripas
          # se dividem igualmente pelo comprimento todo, não face por face
          @vaos = []
          grupos, soltas = faixas(faces)
          plano = grupos.map { |fx| distribuir_na_faixa(fx, larg, vao, recuo, vertical, p['alinhar'].to_s) } +
                  soltas.map { |f, tr| distribuir_na_face(f, tr, larg, vao, recuo, vertical, p['alinhar'].to_s) }
          total = plano.sum { |pl| (pl[:partes] || [pl]).sum { |pt| pt[:ripas].size } }
          return B.erro('Nenhuma ripa coube na face. Diminua a largura ou o recuo.') if total.zero?
          return B.erro("Ficariam #{total} ripas: é demais para uma vez só (máximo #{MAX_RIPAS}). Aumente o espaço entre elas ou faça por partes.") if total > MAX_RIPAS
          cr = cor(p['cor_ripa'], 'freijo')
          cf = cor(p['cor_fundo'], 'grafite')
          comps = []
          B.operacao('planê.mob · ripado') do
            mat = B.material("planê.mob · ripa #{cr[0]}", cr[1])
            fmat = fundo ? B.material("planê.mob · fundo do ripado #{cf[0]}", cf[1]) : nil
            cache = {}
            plano.each do |pl|
              g = B.model.active_entities.add_group
              g.name = pl[:partes] ? 'Ripado (curvo)' : 'Ripado'
              g.layer = B.etiqueta('planê.mob · ripado')
              (pl[:partes] || [pl]).each do |pt|
              fr = pt[:fr]
              if fundo
                fg = g.entities.add_group
                fg.name = 'Fundo'
                painel(fg.entities, pt[:fora], pt[:furos], fr, fesp)
                fg.material = fmat
              end
              pt[:ripas].each do |rp|
                if rp.is_a?(Hash)
                  # ripa cortada na curva da face: um grupo próprio com o contorno de verdade
                  comps << rp[:comp]
                  rg = g.entities.add_group
                  rg.name = 'Ripa (na curva)'
                  f = rg.entities.add_face(rp[:pts].map { |q| G.para_3d(q, fr, fesp) })
                  if f
                    f.reverse! if f.normal.dot(fr[:n]) > 0
                    f.pushpull(-prof)
                  end
                  rg.material = mat
                  next
                end
                x0, y0, w, h = rp
                c = vertical ? h : w
                comps << c
                chave = format('%s %.2f', vertical ? 'v' : 'h', B.to_cm(c))
                d = cache[chave] ||= ripa_def(larg, c, prof, vertical)
                o = G.para_3d([x0, y0], fr, fesp)
                inst = g.entities.add_instance(d, Geom::Transformation.axes(o, fr[:u], fr[:v], fr[:n]))
                inst.material = mat
              end
              end
              B.marcar(g, 'ripado', 'opcoes' => JSON.generate(p))
            end
          end
          barra = B.cm([B.num(p['barra'], 300), 30].max)
          barras = barras_necessarias(comps, barra)
          area = plano.sum { |pl| (pl[:partes] || [pl]).sum { |pt| B.m2(G.area(pt[:fora]) - pt[:furos].sum { |hh| G.area(hh) }) } }
          nfaces = plano.sum { |pl| (pl[:partes] || [pl]).size }
          curvas = plano.count { |pl| pl[:partes] }
          onde = curvas.positive? ? "#{nfaces} face(s), #{curvas} superfície(s) curva(s) com as ripas divididas por igual" : "#{nfaces} face(s)"
          B.ok("Ripado feito: #{total} ripas em #{onde}. Um Ctrl+Z desfaz.",
               'stats' => [['ripas', total.to_s], ['metros de ripa', "#{B.br(B.to_m(comps.sum))} m"],
                           ["barras de #{B.br(B.to_cm(barra), 0)} cm", barras.to_s], ['área', "#{B.br(area)} m²"]] + espaco_real(vao))
        end

        def distribuir_na_face(face, tr, larg, vao, recuo, vertical, alinhar)
          fr = G.referencial(face, tr)
          fora, furos = G.contornos_2d(face, tr, fr)
          { fr: fr, fora: fora, furos: furos, ripas: posicoes([fora] + furos, larg, vao, recuo, vertical, alinhar) }
        end

        # faces da seleção; um grupo com a forma dentro de outro grupo (ou componente) também vale
        LIMITE_FACES = 200_000

        def ripado?(e)
          e.name.to_s.start_with?('Ripado') || e.name.to_s.start_with?('Ripa ')
        end

        # faces de ents e dos grupos/componentes de dentro (até 4 níveis), com a transformação até o contexto
        def coletar(ents, tr, nivel, out)
          ents.each do |e|
            break if out.size >= LIMITE_FACES
            if e.is_a?(Sketchup::Face)
              out << [e, tr]
            elsif nivel.positive? && B.instancia?(e) && !(e.respond_to?(:hidden?) && e.hidden?) && !ripado?(e)
              coletar(B.entidades_de(e), tr * e.transformation, nivel - 1, out)
            end
          end
          out
        end

        # faces soltas selecionadas + as dos grupos e componentes selecionados (e dos grupos de dentro deles,
        # como um canto curvo num grupo próprio)
        def faces_da_selecao
          sel = B.selecao.to_a
          faces = sel.grep(Sketchup::Face).map { |f| [f, B.ident] }
          sel.select { |e| B.instancia?(e) && !ripado?(e) }.each { |e| coletar(B.entidades_de(e), e.transformation, 4, faces) }
          faces
        end

        def chave_face(f, tr)
          o = f.vertices[0].position.transform(tr)
          [f.respond_to?(:entityID) ? f.entityID : f.object_id, o.x.round(2), o.y.round(2), o.z.round(2)]
        end

        # As faces dadas e todas as faces de pé que continuam delas sem canto vivo (a curva toda e as partes
        # retas), mesmo em outro grupo ou componente do contexto aberto. Canto de 90° para a busca.
        def superficie(sementes)
          cands = coletar(B.model.active_entities, B.ident, 4, [])
          segs = []
          indice = {}
          por = lambda do |f, tr|
            fr = G.referencial(f, tr)
            next nil if fr[:n].z.abs > 0.05
            k = chave_face(f, tr)
            indice[k] ||= begin
              segs << { face: f, tr: tr, fr: fr }
              segs.size - 1
            end
          end
          ini = sementes.map { |f, tr| por.call(f, tr) }.compact
          return sementes if ini.empty?
          cands.each { |f, tr| por.call(f, tr) }
          viz = ligacoes(segs)
          visto = {}
          fila = ini.dup
          ini.each { |x| visto[x] = true }
          until fila.empty?
            a = fila.shift
            viz[a].each do |b, _|
              next if visto[b]
              visto[b] = true
              fila << b
            end
          end
          # só parede reta em volta (pedaços do mesmo plano, sem curva nenhuma): fica o que foi pedido
          n0 = segs[ini[0]][:fr][:n]
          return sementes if visto.keys.all? { |x| segs[x][:fr][:n].dot(n0).abs > 0.9998 }
          deitadas = sementes.select { |f, tr| G.referencial(f, tr)[:n].z.abs > 0.05 }
          deitadas + visto.keys.sort.map { |x| [segs[x][:face], segs[x][:tr]] }
        end

        # ---- superfície curva em segmentos ----
        # Junta as faces de pé que se tocam numa aresta vertical com pouca dobra (até 40°): são os segmentos de
        # um cilindro ou de uma parede curva. Devolve [faixas, faces soltas]; cada faixa é a lista ordenada de
        # segmentos { face, tr, fr, a0, a1, lab, fora, furos } (a cresce no sentido u de todas) e se é fechada.
        DOBRA_MAX = Math.cos(40 * Math::PI / 180)

        # quem encosta em quem: faces de pé que dividem uma linha vertical (mesma posição em planta, com altura
        # em comum) e com pouca dobra entre elas. segs: [{ face:, tr:, fr: } ou nil] → { i => [[j, ponto], ...] }
        def ligacoes(segs)
          verts = [] # [i, x, y, z0, z1, ponto]
          segs.each_with_index do |sg, i|
            next unless sg
            sg[:face].edges.each do |e|
              p1 = e.start.position.transform(sg[:tr])
              p2 = e.end.position.transform(sg[:tr])
              d = p1.vector_to(p2)
              next if d.length < 1e-6 || d.normalize.z.abs < 0.99
              verts << [i, p1.x, p1.y, [p1.z, p2.z].min, [p1.z, p2.z].max, p1]
            end
          end
          tol_xy = 0.02 # ~0,5 mm
          celulas = Hash.new { |h, k| h[k] = [] }
          verts.each_with_index { |v, k| celulas[[(v[1] / 0.1).floor, (v[2] / 0.1).floor]] << k }
          viz = Hash.new { |h, k| h[k] = [] }
          verts.each_with_index do |v, k|
            cx = (v[1] / 0.1).floor
            cy = (v[2] / 0.1).floor
            (-1..1).each do |dx|
              (-1..1).each do |dy|
                celulas[[cx + dx, cy + dy]].each do |k2|
                  next unless k2 > k
                  w = verts[k2]
                  next if w[0] == v[0]
                  next if (w[1] - v[1]).abs > tol_xy || (w[2] - v[2]).abs > tol_xy
                  next if [v[4], w[4]].min - [v[3], w[3]].max < 0.1 # precisa de altura em comum
                  i = v[0]
                  j = w[0]
                  next if segs[i][:fr][:n].dot(segs[j][:fr][:n]).abs < DOBRA_MAX
                  next if viz[i].any? { |x, _| x == j }
                  viz[i] << [j, v[5]]
                  viz[j] << [i, v[5]]
                end
              end
            end
          end
          viz
        end

        def faixas(faces)
          segs = faces.map do |f, tr|
            fr = G.referencial(f, tr)
            next nil if fr[:n].z.abs > 0.05
            { face: f, tr: tr, fr: fr, invertida: false }
          end
          # arestas verticais pela posição no modelo (não pela entidade): pega faces viradas ao contrário,
          # faces de grupos diferentes e o mesmo objeto do SketchUp visto por caminhos diferentes
          # (liga pela linha vertical em planta e pela altura em comum: as arestas não precisam ser do mesmo
          # tamanho, como quando a parte reta desce até o piso e a curva para no rodapé)
          viz = ligacoes(segs)
          # mesma orientação em cada pedaço ligado: vale a da maioria das faces (as ripas vão para fora)
          comp = {}
          viz.each_key do |r|
            next if comp[r]
            membros = []
            sinal = { r => 1 }
            fila = [r]
            comp[r] = r
            until fila.empty?
              a = fila.shift
              membros << a
              viz[a].each do |b, _|
                next if comp[b]
                comp[b] = r
                sinal[b] = sinal[a] * (segs[a][:fr][:n].dot(segs[b][:fr][:n]) >= 0 ? 1 : -1)
                fila << b
              end
            end
            virar = membros.count { |x| sinal[x] < 0 } > membros.size / 2.0 ? 1 : -1
            membros.each do |x|
              next unless sinal[x] == virar
              fr = segs[x][:fr]
              segs[x][:fr] = { origem: fr[:origem], u: fr[:u].reverse, v: fr[:v], n: fr[:n].reverse }
            end
          end
          segs.each do |sg|
            next unless sg
            fora, furos = G.contornos_2d(sg[:face], sg[:tr], sg[:fr])
            as = fora.map(&:first)
            sg.merge!(a0: as.min, a1: as.max, fora: fora, furos: furos, lab: [fora] + furos)
          end
          prox = {}
          ant = {}
          viz.each do |i, lista|
            lista.each do |j, pt|
              si, sj = segs[i], segs[j]
              ai = G.para_2d(pt, si[:fr])[0]
              aj = G.para_2d(pt, sj[:fr])[0]
              ti = [(si[:a1] - si[:a0]) * 0.02, 0.01].max
              tj = [(sj[:a1] - sj[:a0]) * 0.02, 0.01].max
              next unless (ai - si[:a1]).abs < ti && (aj - sj[:a0]).abs < tj
              prox[i] = j
              ant[j] = i
            end
          end
          usados = {}
          grupos = []
          # cadeias abertas começam onde não há anterior; as que sobram são fechadas (cilindro, ilha)
          (prox.keys.reject { |i| ant.key?(i) } + prox.keys).each do |i0|
            next if usados[i0]
            cadeia = [i0]
            k = i0
            while (j = prox[k]) && !cadeia.include?(j) && !usados[j]
              cadeia << j
              k = j
            end
            next if cadeia.size < 2
            cadeia.each { |x| usados[x] = true }
            grupos << { segs: cadeia.map { |x| segs[x] }, fechada: prox[k] == i0 }
          end
          soltas = faces.each_index.reject { |i| usados[i] }.map { |i| faces[i] }
          [grupos, soltas]
        end

        # ripas divididas por igual ao longo da faixa: cada ripa vai na face onde cai o seu meio
        def distribuir_na_faixa(fx, larg, vao, recuo, vertical, alinhar)
          sg = fx[:segs]
          ini_s = []
          acc = 0.0
          sg.each { |x| ini_s << acc; acc += x[:a1] - x[:a0] }
          total = acc
          partes = sg.map { |x| { fr: x[:fr], fora: x[:fora], furos: x[:furos], ripas: [] } }
          passo = larg + vao
          if vertical
            if fx[:fechada]
              # volta fechada: o espaço se ajusta para a última ripa fechar com a primeira (mais perto do pedido)
              n = [(total / passo).round, 1].max
              meios = Array.new(n) { |k| (k + 0.5) * total / n }
              anotar_vao(total / n, larg)
            else
              util = total - 2 * recuo
              return { partes: partes } if util < larg
              ini, p_, n = grade(util, larg, vao, alinhar)
              anotar_vao(p_, larg)
              meios = Array.new(n) { |k| recuo + ini + larg / 2.0 + k * p_ }
            end
            meios.each do |m|
              i = (ini_s.rindex { |s0| s0 <= m } || 0)
              x = sg[i]
              a_c = x[:a0] + (m - ini_s[i])
              e = [(x[:a1] - x[:a0]) * 0.02, 1e-3].max
              cs = [a_c - larg / 2.0, a_c, a_c + larg / 2.0].map { |c| [[c, x[:a0] + e].max, x[:a1] - e].min }
              iv = cs.map { |c| trechos(x[:lab], c) }.reduce { |p1, p2| cruzar(p1, p2) }
              iv.each do |b0, b1|
                b0 += recuo
                b1 -= recuo
                next if b1 - b0 < larg * 0.5
                partes[i][:ripas] << [a_c - larg / 2.0, b0, larg, b1 - b0]
              end
            end
          else
            # deitadas: cada fileira corre a faixa inteira, um pedaço reto em cada face (as alturas são as mesmas)
            zs = sg.flat_map { |x| x[:fora].map { |q| G.para_3d(q, x[:fr]).z } }
            z0 = zs.min + recuo
            z1 = zs.max - recuo
            return { partes: partes } if z1 - z0 < larg
            zi, pz, n = grade(z1 - z0, larg, vao, alinhar)
            zi += z0
            anotar_vao(pz, larg)
            n.times do |k|
              zb = zi + k * pz
              sg.each_with_index do |x, i|
                bz = zb - x[:fr][:origem].z
                a0 = x[:a0]
                a1 = x[:a1]
                a0 += recuo if i.zero? && !fx[:fechada]
                a1 -= recuo if i == sg.size - 1 && !fx[:fechada]
                next if a1 - a0 < larg * 0.25
                partes[i][:ripas] << [a0, bz, a1 - a0, larg]
              end
            end
          end
          { partes: partes }
        end

        # Onde cada ripa começa num trecho de comprimento util: [início da 1ª, passo, quantidade].
        # 'ajustar' (do início ao fim): a 1ª ripa encosta no começo e a última no fim; a largura da ripa
        # fica a escolhida e o espaço muda o mínimo para fechar (o mais perto do pedido)
        def grade(util, larg, vao, alinhar)
          return [0.0, larg + vao, 0] if util < larg
          passo = larg + vao
          if alinhar == 'ajustar'
            n = [((util + vao) / passo).round, 1].max
            n -= 1 while n > 1 && (util - n * larg) / (n - 1) < 0
            return [(util - larg) / 2.0, passo, 1] if n == 1
            return [0.0, larg + (util - n * larg) / (n - 1), n]
          end
          n = ((util - larg) / passo).floor + 1
          ini = alinhar == 'inicio' ? 0.0 : (util - (n - 1) * passo - larg) / 2.0
          [ini, passo, n]
        end

        # o espaço que ficou de fato (muda quando a distribuição fecha do início ao fim ou na volta inteira)
        def espaco_real(vao)
          vs = (@vaos || []).select { |v| v >= 0 }
          return [] if vs.empty? || vs.all? { |v| (v - vao).abs < 0.005.cm }
          lo, hi = vs.minmax.map { |v| B.br(B.to_cm(v), 2) }
          [['espaço entre ripas', lo == hi ? "#{lo} cm" : "#{lo} a #{hi} cm"]]
        end

        def anotar_vao(passo, larg)
          (@vaos ||= []) << passo - larg
        end

        # retângulos [x, y, largura, altura] das ripas no plano da face (furos ficam livres)
        def posicoes(contornos, larg, vao, recuo, vertical, alinhar)
          # trabalha em (a, b): a atravessa as ripas, b corre ao longo delas
          ab = ->(q) { vertical ? q : [q[1], q[0]] }
          xy = ->(a, b) { vertical ? [a, b] : [b, a] }
          lab = contornos.map { |l| l.map { |q| ab.call(q) } }
          as = lab[0].map(&:first)
          amin = as.min + recuo
          amax = as.max - recuo
          ripas = []
          return ripas if amax - amin < larg
          ini, passo, n = grade(amax - amin, larg, vao, alinhar)
          ini += amin
          anotar_vao(passo, larg)
          eps = [larg * 0.02, 1e-3].max
          n.times do |k|
            a0 = ini + k * passo
            a1 = a0 + larg
            iv = [a0 + eps, (a0 + a1) / 2.0, a1 - eps].map { |c| trechos(lab, c) }.reduce { |x, y| cruzar(x, y) }
            iv.each do |b0, b1|
              curva = na_curva(lab, a0, a1, eps, (b0 + b1) / 2.0, recuo, larg)
              if curva
                ripas << { pts: curva[:pts].map { |a, b| xy.call(a, b) }, comp: curva[:comp] }
                next
              end
              b0 += recuo
              b1 -= recuo
              next if b1 - b0 < larg * 0.5
              x, y = xy.call(a0, b0)
              ripas << (vertical ? [x, y, larg, b1 - b0] : [x, y, b1 - b0, larg])
            end
          end
          ripas
        end

        # Onde a borda da face é curva (arco, canto arredondado, rampa), a ponta da ripa segue o contorno em
        # vez de parar na altura mais baixa: amostra a borda ao longo da largura da ripa e devolve o contorno
        # [a, b] da ripa, com o recuo medido na perpendicular da borda. Borda reta: nil (fica o retângulo).
        AMOSTRAS = 9
        def na_curva(lab, a0, a1, eps, meio, recuo, larg)
          as = Array.new(AMOSTRAS) { |i| a0 + eps + (a1 - a0 - 2 * eps) * i / (AMOSTRAS - 1).to_f }
          iv = as.map { |c| trechos(lab, c).find { |x, y| x <= meio && y >= meio } }
          return nil if iv.any?(&:nil?)
          lo = iv.map(&:first)
          hi = iv.map(&:last)
          tol = [larg * 0.01, 0.02].max
          return nil if lo.max - lo.min < tol && hi.max - hi.min < tol
          # degrau (canto de porta, janela): não é curva, a ripa fica reta e para antes dele
          salto = [larg * 2, (a1 - a0)].max
          return nil if [lo, hi].any? { |vs| vs.each_cons(2).any? { |x, y| (y - x).abs > salto } }
          inclina = lambda do |vs, i|
            j0 = [i - 1, 0].max
            j1 = [i + 1, vs.size - 1].min
            (vs[j1] - vs[j0]) / (as[j1] - as[j0])
          end
          lo = lo.each_with_index.map { |v, i| v + recuo * Math.sqrt(1 + inclina.call(lo, i)**2) }
          hi = hi.each_with_index.map { |v, i| v - recuo * Math.sqrt(1 + inclina.call(hi, i)**2) }
          return nil if lo.zip(hi).any? { |x, y| y - x < larg * 0.5 }
          # as pontas da ripa vão até a0 e a1 (as amostras começam e terminam um pouquinho para dentro)
          as[0] = a0
          as[-1] = a1
          pts = as.zip(lo) + as.zip(hi).reverse
          { pts: pts, comp: hi.max - lo.min }
        end

        # trechos de b onde a reta a = c está dentro da face
        def trechos(contornos, c)
          bs = []
          contornos.each do |l|
            l.each_with_index do |p1, i|
              p2 = l[(i + 1) % l.size]
              next if (p1[0] > c) == (p2[0] > c)
              t = (c - p1[0]) / (p2[0] - p1[0])
              bs << p1[1] + t * (p2[1] - p1[1])
            end
          end
          bs.sort.each_slice(2).select { |x| x.size == 2 && x[1] - x[0] > 1e-6 }
        end

        def cruzar(a, b)
          out = []
          a.each do |a0, a1|
            b.each do |b0, b1|
              lo = [a0, b0].max
              hi = [a1, b1].min
              out << [lo, hi] if hi - lo > 1e-6
            end
          end
          out
        end

        # componente de uma ripa (reaproveita se já existir com a mesma medida)
        def ripa_def(larg, comp, prof, vertical)
          nome = "planê.mob · ripa #{B.br(B.to_cm(larg), 1)} × #{B.br(B.to_cm(prof), 1)} × #{B.br(B.to_cm(comp), 1)} cm#{vertical ? '' : ' (deitada)'}"
          d = B.model.definitions[nome]
          return d if d && d.entities.grep(Sketchup::Face).size >= 6
          d ||= B.model.definitions.add(nome)
          w = vertical ? larg : comp
          h = vertical ? comp : larg
          f = d.entities.add_face([0, 0, 0], [w, 0, 0], [w, h, 0], [0, h, 0])
          f.reverse! if f.normal.z > 0
          f.pushpull(-prof)
          d
        end

        def painel(ents, fora, furos, fr, esp)
          f = ents.add_face(fora.map { |q| G.para_3d(q, fr) })
          return unless f
          furos.each do |hh|
            hf = ents.add_face(hh.map { |q| G.para_3d(q, fr) })
            hf.erase! if hf && hf.valid? && !hf.equal?(f)
          end
          f.reverse! if f.normal.dot(fr[:n]) > 0
          f.pushpull(-esp)
        end

        # barras comerciais (encaixa os pedaços nas barras, o maior primeiro)
        def barras_necessarias(comps, barra)
          sobra = []
          comps.sort.reverse_each do |l|
            while l > barra
              sobra << 0
              l -= barra
            end
            i = sobra.index { |r| r >= l }
            i ? sobra[i] -= l : sobra << barra - l
          end
          sobra.size
        end
      end
    end
  end
end
