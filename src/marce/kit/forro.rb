# planê.mob · ferramentas — forro: rebaixado com tabica (junta na parede), cortineiro na janela,
# sanca fechada ou aberta, ou só moldura de teto. Tudo a partir da face do piso do ambiente.
module ArqLais
  module Marce
    module Kit
      module Forro
        B = Base
        G = Geom2
        TIPOS = %w[rebaixado sanca moldura].freeze
        MOLDURAS = %w[reta chanfro cove degrau classica].freeze
        NOMES = { 'rebaixado' => 'Forro', 'sanca' => 'Forro com sanca', 'moldura' => 'Moldura de teto' }.freeze

        module_function

        def handle(acao, p)
          case acao
          when 'build'
            faces = B.faces_selecionadas.select { |f, tr| B.deitada?(f, tr) }
            return B.erro('Selecione a face do piso do ambiente (ou use "clicar no piso").') if faces.empty?
            fazer(faces, B.selecao.grep(Sketchup::Edge), p)
          when 'pick'
            Sketchup.active_model.select_tool(
              Pickers::FacePicker.new('Forro: clique no piso do ambiente') do |face, tr, _pt|
                Sketchup.active_model.select_tool(nil)
                res = if !B.deitada?(face, tr)
                        B.erro('Essa face não está deitada: clique no piso do ambiente.')
                      else
                        begin
                          fazer([[face, tr]], [], p)
                        rescue StandardError => e
                          B.erro("Não foi possível: #{e.message}")
                        end
                      end
                Kit.avisar('forro', res)
              end
            )
            B.ok('Clique no piso do ambiente (pode ser dentro de um grupo). Esc cancela.', 'clicando' => true)
          else
            B.erro('Ação desconhecida.')
          end
        end

        def fazer(faces, linhas, p)
          tipo = TIPOS.include?(p['tipo'].to_s) ? p['tipo'].to_s : 'rebaixado'
          cort = B.lig?(p['cortineiro']) && tipo != 'moldura'
          return B.erro('Para o cortineiro, selecione também (com Shift) a linha do piso junto à janela, e use "fazer na seleção".') if cort && linhas.empty?
          st = Hash.new(0.0)
          B.operacao('planê.mob · forro') do
            grp = B.model.active_entities.add_group
            faces.each { |face, tr| ambiente(grp.entities, face, tr, tipo, cort, linhas, p, st) }
            grp.material = B.material('planê.mob · gesso', 'FAFAF8')
            grp.name = NOMES[tipo]
            grp.layer = B.etiqueta('planê.mob · forro')
            B.marcar(grp, 'forro', 'area_m2' => B.m2(st[:area]), 'tipo' => tipo)
          end
          a = B.m2(st[:area])
          stats = []
          stats << ['área de forro', "#{B.br(a)} m²"] << ['placas 1,20 × 2,40 (+10%)', placas(a).to_s] if a > 0
          stats << ['tabica', "#{B.br(B.to_m(st[:tabica]))} m"] if st[:tabica] > 0
          stats << ['cortineiro', "#{B.br(B.to_m(st[:cort]))} m"] if st[:cort] > 0
          stats << ['moldura', "#{B.br(B.to_m(st[:moldura]))} m"] if st[:moldura] > 0
          B.ok("#{NOMES[tipo]} feito. Um Ctrl+Z desfaz.", 'stats' => stats)
        end

        def placas(area_m2)
          (area_m2 * 1.1 / 2.88).ceil
        end

        def ambiente(e, face, tr, tipo, cort, linhas, p, st)
          fr = G.referencial(face, tr)
          fora = G.anti_horario(G.limpar(G.contornos_2d(face, tr, fr)[0]))
          alt = B.cm(B.num(p['alt'], 260))
          esp = B.cm(B.num(p['esp'], 1.25))
          if tipo == 'moldura'
            prf = moldura(p['mold_modelo'].to_s, B.num(p['mold_tam'], 6)).map { |u, v| [B.cm(u), B.cm(v)] }
            g = e.add_group
            g.name = 'Moldura'
            st[:moldura] += Sweep.puxar(g.entities, fora, true, prf, ->(q, v) { G.para_3d(q, fr, alt - v) })
            if B.lig?(p['teto'])
              placa(e, fora, alt, esp, fr)
              st[:area] += G.area(fora)
            end
            return
          end
          # recuo de cada lado: tabica (junta na parede) ou cortineiro (na janela)
          tab = B.lig?(p['tabica'], true) ? B.cm(B.num(p['tab_larg'], 3)) : 0.0
          cl = B.cm(B.num(p['cort_larg'], 15))
          e_cort = (0...fora.size).map { |i| cort && perto_da_linha?(fora[i], fora[(i + 1) % fora.size], linhas, fr) }
          dist = e_cort.map { |c| c ? cl : tab }
          borda = recuar(fora, dist)
          raise 'O recuo ficou maior que o ambiente.' if G.area_com_sinal(borda) <= 0 || virou?(fora, borda)
          # tabica: fundo escuro acima do forro (a sombra da junta)
          if tab > 0
            tp = B.cm(B.num(p['tab_prof'], 3))
            g = e.add_group
            fora.each_index do |i|
              next if e_cort[i]
              a = fora[i]
              b = fora[(i + 1) % fora.size]
              a2 = borda[i]
              b2 = borda[(i + 1) % fora.size]
              f = begin
                g.entities.add_face([a, b, b2, a2].map { |q| G.para_3d(q, fr, alt + tp) })
              rescue StandardError
                nil
              end
              st[:tabica] += G.len(G.sub(b, a)) if f
            end
            g.material = B.material('planê.mob · tabica', '2F3A44')
            g.name = 'Tabica'
          end
          # cortineiro: espelho vertical na borda do forro e fundo fechando até a parede
          if cort
            ch = B.cm(B.num(p['cort_alt'], 20))
            g = e.add_group
            fora.each_index do |i|
              next unless e_cort[i]
              a = fora[i]
              b = fora[(i + 1) % fora.size]
              a2 = borda[i]
              b2 = borda[(i + 1) % fora.size]
              begin
                g.entities.add_face([a2, b2].map { |q| G.para_3d(q, fr, alt) } + [b2, a2].map { |q| G.para_3d(q, fr, alt + ch) })
                g.entities.add_face([a, b, b2, a2].map { |q| G.para_3d(q, fr, alt + ch) })
              rescue StandardError
                nil
              end
              st[:cort] += G.len(G.sub(b, a))
            end
            g.name = 'Cortineiro'
          end
          if tipo == 'sanca'
            larg = B.cm(B.num(p['sanca_larg'], 40))
            desc = B.cm(B.num(p['sanca_desc'], 15))
            dentro = G.deslocar(borda, larg, true)
            raise 'A sanca é larga demais para este ambiente.' if G.area_com_sinal(dentro) <= 0 || virou?(borda, dentro)
            anel(e, borda, dentro, alt - desc, esp, fr)
            if p['sanca_tipo'] == 'aberta'
              aba = B.cm(B.num(p['sanca_aba'], 5))
              faixa(e, dentro, alt - desc + esp, aba, fr) # aba virada para cima: a luz sai pela fresta
            else
              faixa(e, dentro, alt - desc, desc, fr) # sanca fechada: espelho até o forro de cima
            end
            placa(e, dentro, alt, esp, fr)
            st[:area] += G.area(borda) + dentro.each_index.sum { |i| G.len(G.sub(dentro[(i + 1) % dentro.size], dentro[i])) } * desc
          else
            placa(e, borda, alt, esp, fr)
            st[:area] += G.area(borda)
          end
        end

        # recuado demais, o contorno passa do meio e algum lado vira ao contrário
        def virou?(antes, depois)
          n = antes.size
          return true if depois.size != n
          (0...n).any? do |i|
            G.dot(G.sub(antes[(i + 1) % n], antes[i]), G.sub(depois[(i + 1) % n], depois[i])) <= 0
          end
        end

        # perfis de moldura de teto em cm: u = da parede para dentro, v = do teto para baixo
        # (a janela desenha os mesmos, em ferramentas.html)
        def moldura(modelo, s)
          s = [s, 1].max
          case modelo
          when 'chanfro' then [[0, 0], [s, 0], [0, s]]
          when 'cove' then [[0, 0], [s, 0]] + Sweep.arco(s, s, s, 270, 180, 8).drop(1)
          when 'degrau' then [[0, 0], [s, 0], [s, s * 0.3], [s * 0.62, s * 0.3], [s * 0.62, s * 0.65], [s * 0.3, s * 0.65], [s * 0.3, s], [0, s]]
          when 'classica'
            [[0, 0], [s, 0], [s, s * 0.15]] + Sweep.arco(s, s * 0.85, s * 0.7, 270, 180, 6).drop(1) + [[s * 0.15, s], [0, s]]
          else [[0, 0], [s, 0], [s, 1.0], [1.0, 1.0], [1.0, s], [0, s]] # reta (cantoneira)
          end
        end

        # a borda do piso coincide com alguma linha selecionada (janela)?
        def perto_da_linha?(a, b, linhas, fr)
          meio = G.mul(G.add(a, b), 0.5)
          linhas.any? do |l|
            p0 = G.para_2d(l.start.position, fr)
            p1 = G.para_2d(l.end.position, fr)
            d = G.sub(p1, p0)
            l2 = G.dot(d, d)
            next false if l2 < 1e-9
            t = G.dot(G.sub(meio, p0), d) / l2
            t >= -0.01 && t <= 1.01 && G.len(G.sub(meio, G.add(p0, G.mul(d, t)))) < B.cm(1)
          end
        end

        # recua cada lado do contorno pela sua distância (anti-horário: para dentro)
        def recuar(poly, dist)
          n = poly.size
          retas = (0...n).map do |i|
            a = poly[i]
            dir = G.unit(G.sub(poly[(i + 1) % n], a))
            [G.add(a, G.mul(G.esquerda(dir), dist[i])), dir]
          end
          (0...n).map do |i|
            l0 = retas[(i - 1) % n]
            l1 = retas[i]
            G.cruzamento(l0[0], l0[1], l1[0], l1[1]) || l1[0]
          end
        end

        def placa(e, poly, z, esp, fr)
          g = e.add_group
          f = g.entities.add_face(poly.map { |q| G.para_3d(q, fr, z) })
          return unless f
          f.reverse! if f.normal.dot(fr[:n]) > 0
          f.pushpull(-esp)
        end

        def anel(e, fora, dentro, z, esp, fr)
          g = e.add_group
          a = g.entities.add_face(fora.map { |q| G.para_3d(q, fr, z) })
          b = g.entities.add_face(dentro.map { |q| G.para_3d(q, fr, z) })
          b.erase! if b && b.valid?
          return unless a && a.valid?
          a.reverse! if a.normal.dot(fr[:n]) > 0
          a.pushpull(-esp)
        end

        # faixa vertical em volta do contorno (espelho da sanca ou aba)
        def faixa(e, poly, z, h, fr)
          g = e.add_group
          poly.each_index do |i|
            a = poly[i]
            b = poly[(i + 1) % poly.size]
            begin
              g.entities.add_face(G.para_3d(a, fr, z), G.para_3d(b, fr, z), G.para_3d(b, fr, z + h), G.para_3d(a, fr, z + h))
            rescue StandardError
              nil
            end
          end
        end
      end
    end
  end
end
