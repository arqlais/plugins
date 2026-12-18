# planê.mob — plano de vistas e cortes de UM móvel (o que está no M01), feito a partir das peças dele.
# Só matemática (caixas em mm, sem SketchUp): o detalhar.rb junta as caixas das peças e monta as cenas.
#
# - Forma: reto ou em L (o canto vazio do retângulo diz qual é o braço e para onde cada braço olha).
# - Módulos: as laterais e divisórias (chapas em pé, finas no sentido do comprimento) dividem o braço;
#   cada módulo ganha um corte lateral bem no meio dele, então o corte sempre passa dentro do móvel,
#   seja ele curto, comprido ou com módulos de larguras diferentes.
# - Cada braço tem o seu corte frontal, no meio da profundidade dele.
# - Frente dos dois lados (ilha, estante dupla face): vista posterior e corte frontal olhando de trás.
# Convenção: o corte tem a normal no sentido do olhar da câmera (a metade entre a câmera e o plano some).
module ArqLais
  module Marce
    module DetalharPlano
      MAX_CAIXAS = 6000
      MAX_CORTES = 16
      PAINEL_FINO = 40.0    # mm: lateral/divisória (no sentido do comprimento)
      MODULO_MIN = 120.0    # mm: vão menor que isto não é módulo

      module_function

      def caixa_total(caixas)
        x0 = y0 = z0 = Float::INFINITY
        x1 = y1 = z1 = -Float::INFINITY
        caixas.each do |c|
          x0 = c[0] if c[0] < x0
          y0 = c[1] if c[1] < y0
          z0 = c[2] if c[2] < z0
          x1 = c[3] if c[3] > x1
          y1 = c[4] if c[4] > y1
          z1 = c[5] if c[5] > z1
        end
        [x0, y0, z0, x1, y1, z1]
      end

      # grade da planta (vista de cima): que pedaços têm peça
      def grade(caixas, tot)
        w = tot[3] - tot[0]
        d = tot[4] - tot[1]
        cel = [[w, d].max / 120.0, 5.0].max
        nx = [(w / cel).ceil, 1].max
        ny = [(d / cel).ceil, 1].max
        occ = Array.new(ny) { Array.new(nx, false) }
        caixas.each do |c|
          i0 = ((c[0] - tot[0]) / cel).floor.clamp(0, nx - 1)
          i1 = ((c[3] - tot[0]) / cel - 1e-6).floor.clamp(0, nx - 1)
          j0 = ((c[1] - tot[1]) / cel).floor.clamp(0, ny - 1)
          j1 = ((c[4] - tot[1]) / cel - 1e-6).floor.clamp(0, ny - 1)
          (j0..j1).each { |j| (i0..i1).each { |i| occ[j][i] = true } }
        end
        { occ: occ, nx: nx, ny: ny, cel: cel }
      end

      # maior retângulo vazio encostado num canto da planta (para achar o L)
      def vazio_no_canto(g, cx, cy)
        nx = g[:nx]
        ny = g[:ny]
        occ = g[:occ]
        melhor = [0, 0, 0]
        hmax = ny
        nx.times do |k|
          i = cx == :min ? k : nx - 1 - k
          h = 0
          while h < hmax
            j = cy == :min ? h : ny - 1 - h
            break if occ[j][i]
            h += 1
          end
          hmax = h
          break if hmax.zero?
          area = (k + 1) * hmax
          melhor = [area, k + 1, hmax] if area > melhor[0]
        end
        melhor
      end

      def forma(caixas, tot, g)
        w = tot[3] - tot[0]
        d = tot[4] - tot[1]
        total = g[:nx] * g[:ny]
        cheios = g[:occ].sum { |r| r.count(true) }
        return [:reto, nil] if total.zero? || cheios.to_f / total >= 0.72 || w < 400 || d < 400
        cands = [[:min, :min], [:max, :min], [:min, :max], [:max, :max]].map { |cx, cy| [cx, cy] + vazio_no_canto(g, cx, cy) }
        cx, cy, area, ki, kj = cands.max_by { |c| c[2] }
        return [:reto, nil] if area.to_f / total < 0.15 || ki >= g[:nx] || kj >= g[:ny]
        # o resto (o L) tem que estar quase todo cheio
        resto = total - area
        return [:reto, nil] if resto <= 0 || cheios.to_f / resto < 0.6
        [:l, { cx: cx, cy: cy, ex: ki * g[:cel], ey: kj * g[:cel] }]
      end

      def braco(rect, f)
        d = [-f[0], -f[1]]
        u = [d[1], -d[0]]
        { 'rect' => rect.map { |v| v.round(1) }, 'f' => f, 'd' => d, 'u' => u }
      end

      def bracos(tot, tipo, l)
        x0, y0, _z0, x1, y1, = tot
        return [braco([x0, y0, x1, y1], [0, -1])] if tipo == :reto
        # braço do comprimento todo (o que tem o canto) e a perna; cada um olha para o lado vazio
        if l[:cy] == :min
          bx = braco([x0, y0 + l[:ey], x1, y1], [0, -1])
          py = [y0, y0 + l[:ey]]
        else
          bx = braco([x0, y0, x1, y1 - l[:ey]], [0, 1])
          py = [y1 - l[:ey], y1]
        end
        by = if l[:cx] == :max
               braco([x0, py[0], x1 - l[:ex], py[1]], [1, 0])
             else
               braco([x0 + l[:ex], py[0], x1, py[1]], [-1, 0])
             end
        comp = ->(b) { r = b['rect']; [(r[2] - r[0]).abs, (r[3] - r[1]).abs].max }
        [bx, by].sort_by { |b| -comp.call(b) }
      end

      def dot2(p, v) p[0] * v[0] + p[1] * v[1] end

      # faixa do braço nos eixos dele: s (comprimento, ao longo de u) e t (profundidade, ao longo de d)
      def faixa(b)
        r = b['rect']
        cantos = [[r[0], r[1]], [r[2], r[1]], [r[0], r[3]], [r[2], r[3]]]
        ss = cantos.map { |p| dot2(p, b['u']) }
        ts = cantos.map { |p| dot2(p, b['d']) }
        [ss.min, ss.max, ts.min, ts.max]
      end

      def dentro?(c, r)
        c[3] > r[0] + 1 && c[0] < r[2] - 1 && c[4] > r[1] + 1 && c[1] < r[3] - 1
      end

      # chapas em pé que dividem o braço (laterais e divisórias): posições ao longo do comprimento
      def modulos(caixas, b, altura)
        s0, s1, t0, t1 = faixa(b)
        prof = t1 - t0
        pos = []
        caixas.each do |c|
          next unless dentro?(c, b['rect'])
          ss = [[c[0], c[1]], [c[3], c[4]]].map { |p| dot2(p, b['u']) }
          ts = [[c[0], c[1]], [c[3], c[4]]].map { |p| dot2(p, b['d']) }
          esp = (ss[1] - ss[0]).abs
          fundo = (ts[1] - ts[0]).abs
          alt = c[5] - c[2]
          next unless esp <= PAINEL_FINO && fundo >= prof * 0.5 && alt >= altura * 0.4
          pos << (ss[0] + ss[1]) / 2.0
        end
        juntas = []
        pos.sort.each { |p| juntas.empty? || p - juntas[-1] > PAINEL_FINO ? juntas << p : juntas[-1] = (juntas[-1] + p) / 2.0 }
        # as pontas do braço contam como divisa quando não há lateral encostada nelas
        juntas.unshift(s0) if juntas.empty? || juntas[0] - s0 > PAINEL_FINO * 1.5
        juntas << s1 if juntas[-1] < s1 - PAINEL_FINO * 1.5
        mods = juntas.each_cons(2).map { |a, z| [a, z] }.select { |a, z| z - a >= MODULO_MIN }
        mods.empty? ? [[s0, s1]] : mods
      end

      def cm(mm) (mm / 10.0).round.to_i end

      # chapas em pé paralelas à frente (fundos, fundo duplo de ilha): intervalos na profundidade
      def paineis_t(caixas, b, altura)
        s0, s1, = faixa(b)
        caixas.each_with_object([]) do |c, out|
          next unless dentro?(c, b['rect'])
          ss = [[c[0], c[1]], [c[3], c[4]]].map { |p| dot2(p, b['u']) }
          ts = [[c[0], c[1]], [c[3], c[4]]].map { |p| dot2(p, b['d']) }.sort
          next unless ts[1] - ts[0] <= PAINEL_FINO && (ss[1] - ss[0]).abs >= (s1 - s0) * 0.5 && c[5] - c[2] >= altura * 0.4
          out << [ts[0].round(1), ts[1].round(1)]
        end
      end

      # corte que cairia dentro de uma chapa paralela a ele vai para o meio do vão mais perto
      def desviar(pos, chapas, lo, hi)
        return pos unless chapas.any? { |a, z| pos >= a - 2 && pos <= z + 2 }
        marcas = [lo] + chapas.sort.flatten + [hi]
        vaos = marcas.each_slice(2).map { |a, z| [a, z] }.select { |a, z| z && z - a > 20 }
        return pos if vaos.empty?
        meio = vaos.map { |a, z| (a + z) / 2.0 }.min_by { |m| (m - pos).abs }
        meio.round(1)
      end

      # Profundidade onde o corte frontal passa: no meio do móvel, ou, se ele tem mais de um bloco na altura
      # (balcão e aéreo no mesmo arquivo), no meio da faixa que os blocos têm em comum, para cortar os dois.
      def meio_dos_blocos(caixas, b, t0, t1)
        meio = (t0 + t1) / 2.0
        ps = caixas.select { |c| dentro?(c, b['rect']) }.map do |c|
          ts = [[c[0], c[1]], [c[3], c[4]]].map { |p| dot2(p, b['d']) }
          [c[2], c[5], ts.min, ts.max]
        end
        blocos = []
        ps.sort_by { |p| p[0] }.each do |z0, z1, a, z|
          if blocos.empty? || z0 > blocos[-1][1] + 5
            blocos << [z0, z1, a, z]
          else
            u = blocos[-1]
            u[1] = [u[1], z1].max
            u[2] = [u[2], a].min
            u[3] = [u[3], z].max
          end
        end
        return meio if blocos.size < 2
        a = blocos.map { |x| x[2] }.max
        z = blocos.map { |x| x[3] }.min
        return meio if z - a < 20 || (meio > a + 5 && meio < z - 5)
        (a + z) / 2.0
      end

      # plano automático
      def analisar(caixas, dois_lados: false)
        caixas = caixas.select { |c| c[3] - c[0] >= 0 && c[4] - c[1] >= 0 && c[5] - c[2] >= 0 }.first(MAX_CAIXAS)
        return nil if caixas.empty?
        tot = caixa_total(caixas)
        g = grade(caixas, tot)
        tipo, l = forma(caixas, tot, g)
        altura = tot[5] - tot[2]
        lista = bracos(tot, tipo, l)
        cortes = []
        lista.each_with_index do |b, bi|
          s0, s1, t0, t1 = faixa(b)
          b['comprimento'] = (s1 - s0).round
          b['profundidade'] = (t1 - t0).round
          mods = modulos(caixas, b, altura)
          b['modulos'] = mods.map { |a, z| [a.round(1), z.round(1)] }
          mods.each_with_index do |(a, z), mi|
            rot = mods.size > 1 ? "módulo #{mi + 1} · #{cm(z - a)} cm" : "no meio · #{cm(z - a)} cm"
            cortes << { 'id' => "b#{bi}l#{mi}", 'tipo' => 'lateral', 'braco' => bi, 'pos' => ((a + z) / 2.0).round(1),
                        'min' => s0.round(1), 'max' => s1.round(1), 'ativo' => cortes.size < MAX_CORTES, 'virar' => false, 'rotulo' => rot }
          end
          b['paineis_t'] = paineis_t(caixas, b, altura)
          cortes << { 'id' => "b#{bi}f", 'tipo' => 'frontal', 'braco' => bi, 'pos' => desviar(meio_dos_blocos(caixas, b, t0, t1), b['paineis_t'], t0, t1).round(1),
                      'min' => t0.round(1), 'max' => t1.round(1), 'ativo' => true, 'virar' => false, 'rotulo' => "no meio da profundidade · #{cm(t1 - t0)} cm" }
        end
        { 'versao' => 1, 'forma' => tipo.to_s, 'caixa' => tot.map { |v| v.round(1) }, 'bracos' => lista, 'cortes' => cortes,
          'dois_lados' => dois_lados ? true : false, 'pegada' => pegada(g, tot) }
      end

      # retângulos da planta para a janela desenhar (linhas da grade juntadas)
      def pegada(g, tot)
        rects = []
        abertos = {}
        g[:ny].times do |j|
          corridas = []
          i = 0
          while i < g[:nx]
            if g[:occ][j][i]
              k = i
              k += 1 while k < g[:nx] && g[:occ][j][k]
              corridas << [i, k]
              i = k
            else
              i += 1
            end
          end
          novos = {}
          corridas.each do |a, z|
            r = abertos[[a, z]]
            if r
              r[3] = j + 1
            else
              r = [a, j, z, j + 1]
              rects << r
            end
            novos[[a, z]] = r
          end
          abertos = novos
        end
        c = g[:cel]
        rects.first(400).map { |a, j, z, k| [(tot[0] + a * c).round(1), (tot[1] + j * c).round(1), [tot[0] + z * c, tot[3]].min.round(1), [tot[1] + k * c, tot[4]].min.round(1)] }
      end

      def norm3(v)
        l = Math.sqrt(v[0]**2 + v[1]**2 + v[2]**2)
        l.zero? ? [0.0, 0.0, -1.0] : v.map { |x| x / l }
      end

      # As cenas que o plano pede, em ordem (nome, direção do olhar, cima, corte: ponto + normal em mm)
      def cenas(plano)
        bs = plano['bracos']
        tot = plano['caixa']
        zc = (tot[2] + tot[5]) / 2.0
        varios = bs.size > 1
        nb = ->(i) { varios ? " · braço #{i + 1}" : '' }
        out = []
        b1 = bs[0]
        bs.each_with_index { |b, i| out << { 'nome' => "Vista frontal#{nb.call(i)}", 'dir' => b['d'] + [0], 'cima' => [0, 0, 1], 'cotas' => varios ? "frontal#{i}" : 'frontal' } }
        out << { 'nome' => 'Vista lateral esquerda', 'dir' => b1['u'] + [0], 'cima' => [0, 0, 1], 'cotas' => 'lateral_esq' }
        out << { 'nome' => 'Vista lateral direita', 'dir' => b1['u'].map { |v| -v } + [0], 'cima' => [0, 0, 1], 'cotas' => 'lateral_dir' }
        if plano['dois_lados']
          bs.each_with_index { |b, i| out << { 'nome' => "Vista posterior#{nb.call(i)}", 'dir' => b['f'] + [0], 'cima' => [0, 0, 1] } }
        end
        out << { 'nome' => 'Vista superior', 'dir' => [0, 0, -1], 'cima' => b1['d'] + [0] }
        # no L, a lateral de um braço é a frontal do outro: a mesma câmera não vira duas cenas
        vistas = []
        out.each { |c| vistas << c unless vistas.any? { |v| v['dir'].zip(c['dir']).all? { |a, b| (a - b).abs < 1e-6 } } }
        out = vistas
        letra = 'A'
        ativos = plano['cortes'].select { |c| c['ativo'] }
        ativos.select { |c| c['tipo'] == 'lateral' }.each do |c|
          b = bs[c['braco'].to_i] || b1
          s0, s1, t0, t1 = faixa(b)
          n = b['u'].map { |v| c['virar'] ? -v : v }
          tc = (t0 + t1) / 2.0
          p = [b['u'][0] * c['pos'] + b['d'][0] * tc, b['u'][1] * c['pos'] + b['d'][1] * tc, zc]
          out << { 'nome' => "Corte lateral #{letra}#{nb.call(c['braco'].to_i)} · #{c['rotulo']}", 'dir' => n + [0], 'cima' => [0, 0, 1], 'cotas' => "corte_#{letra}",
                   'corte' => { 'ponto' => p, 'normal' => n + [0], 'nome' => "Corte #{letra}", 'simbolo' => letra, 'tipo' => 'lateral', 'braco' => c['braco'].to_i, 'pos' => c['pos'] } }
          letra = letra.next
          _ = [s0, s1]
        end
        frontais = ativos.select { |c| c['tipo'] == 'frontal' }
        frontais.each do |c|
          b = bs[c['braco'].to_i] || b1
          s0, s1, t0, t1 = faixa(b)
          sc = (s0 + s1) / 2.0
          lados = [[c['virar'] ? -1 : 1, '', c['pos']]]
          # de trás: espelhado na profundidade (numa ilha, passa no módulo de trás) e fora das chapas
          lados << [c['virar'] ? 1 : -1, ' (de trás)', desviar(t0 + t1 - c['pos'], b['paineis_t'] || [], t0, t1)] if plano['dois_lados']
          lados.each do |sinal, extra, pos|
            p = [b['d'][0] * pos + b['u'][0] * sc, b['d'][1] * pos + b['u'][1] * sc, zc]
            n = b['d'].map { |v| v * sinal }
            out << { 'nome' => "Corte frontal #{letra}#{nb.call(c['braco'].to_i)}#{extra}", 'dir' => n + [0], 'cima' => [0, 0, 1], 'cotas' => "corte_#{letra}",
                     'corte' => { 'ponto' => p, 'normal' => n + [0], 'nome' => "Corte #{letra}", 'simbolo' => letra, 'tipo' => 'frontal', 'braco' => c['braco'].to_i, 'pos' => pos } }
            letra = letra.next
          end
        end
        iso = if varios
                d = [bs[0]['d'][0] + bs[1]['d'][0], bs[0]['d'][1] + bs[1]['d'][1]]
                [d[0], d[1], -0.8 * Math.sqrt(d[0]**2 + d[1]**2)]
              else
                [b1['u'][0] + b1['d'][0], b1['u'][1] + b1['d'][1], -0.8]
              end
        out << { 'nome' => 'Isométrica', 'dir' => norm3(iso), 'cima' => [0, 0, 1] }
        out.each_with_index { |c, i| c['nome'] = format('%02d %s', i + 1, c['nome']) }
        out
      end

      # junta o que a pessoa ajustou (cortes ligados, posição, virar, cortes a mais) com o plano automático
      def ajustar(auto, mudado)
        return auto unless mudado.is_a?(Hash)
        p = Marshal.load(Marshal.dump(auto))
        p['dois_lados'] = mudado['dois_lados'] ? true : false if mudado.key?('dois_lados')
        return p unless mudado['cortes'].is_a?(Array)
        nb = p['bracos'].size
        p['cortes'] = mudado['cortes'].map do |c|
          next nil unless c.is_a?(Hash) && %w[lateral frontal].include?(c['tipo'])
          bi = c['braco'].to_i
          next nil unless bi >= 0 && bi < nb
          s0, s1, t0, t1 = faixa(p['bracos'][bi])
          mn, mx = c['tipo'] == 'lateral' ? [s0, s1] : [t0, t1]
          pos = c['pos'].to_f.clamp(mn, mx)
          { 'id' => c['id'].to_s[0, 20], 'tipo' => c['tipo'], 'braco' => bi, 'pos' => pos.round(1), 'min' => mn.round(1), 'max' => mx.round(1),
            'ativo' => c['ativo'] ? true : false, 'virar' => c['virar'] ? true : false, 'rotulo' => c['rotulo'].to_s[0, 60] }
        end.compact.first(MAX_CORTES * 2)
        p
      end
    end
  end
end
