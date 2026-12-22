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
            faces = B.faces_selecionadas
            return B.erro('Selecione a face (parede, forro, porta) onde vai o ripado, ou use "clicar na face".') if faces.empty?
            fazer(faces, p)
          when 'pick'
            Sketchup.active_model.select_tool(
              Pickers::FacePicker.new('Ripado: clique na face onde vão as ripas') do |face, tr, _pt|
                Sketchup.active_model.select_tool(nil)
                res = begin
                  fazer([[face, tr]], p)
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
          plano = faces.map { |f, tr| distribuir_na_face(f, tr, larg, vao, recuo, vertical, p['alinhar'].to_s) }
          total = plano.sum { |pl| pl[:ripas].size }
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
              fr = pl[:fr]
              g = B.model.active_entities.add_group
              g.name = 'Ripado'
              g.layer = B.etiqueta('planê.mob · ripado')
              if fundo
                fg = g.entities.add_group
                fg.name = 'Fundo'
                painel(fg.entities, pl[:fora], pl[:furos], fr, fesp)
                fg.material = fmat
              end
              pl[:ripas].each do |rp|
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
              B.marcar(g, 'ripado', 'opcoes' => JSON.generate(p))
            end
          end
          barra = B.cm([B.num(p['barra'], 300), 30].max)
          barras = barras_necessarias(comps, barra)
          area = plano.sum { |pl| B.m2(G.area(pl[:fora]) - pl[:furos].sum { |hh| G.area(hh) }) }
          B.ok("Ripado feito: #{total} ripas em #{plano.size} face(s). Um Ctrl+Z desfaz.",
               'stats' => [['ripas', total.to_s], ['metros de ripa', "#{B.br(B.to_m(comps.sum))} m"],
                           ["barras de #{B.br(B.to_cm(barra), 0)} cm", barras.to_s], ['área', "#{B.br(area)} m²"]])
        end

        def distribuir_na_face(face, tr, larg, vao, recuo, vertical, alinhar)
          fr = G.referencial(face, tr)
          fora, furos = G.contornos_2d(face, tr, fr)
          { fr: fr, fora: fora, furos: furos, ripas: posicoes([fora] + furos, larg, vao, recuo, vertical, alinhar) }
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
          passo = larg + vao
          ripas = []
          return ripas if amax - amin < larg
          n = ((amax - amin - larg) / passo).floor + 1
          ini = alinhar == 'inicio' ? amin : amin + (amax - amin - (n - 1) * passo - larg) / 2.0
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
