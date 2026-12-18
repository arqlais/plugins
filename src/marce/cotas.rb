# planê.mob — cotas do móvel no M01 (no modelo, não na janela do LayOut).
# Só matemática (peças em mm, sem SketchUp): o detalhar.rb põe as cotas no modelo, cada vista na
# sua etiqueta, e cada cena mostra só as cotas dela.
#
# Vista frontal (de cada braço):
# - largura total e a largura de cada módulo embaixo; altura à direita, em corrente: do piso até o
#   móvel (suspenso), cada bloco do móvel e o vão entre a bancada e o aéreo; altura total por fora.
# - cada gaveta cotada (a altura de cada frente), do lado do móvel mais perto do gaveteiro.
# - ripas: a largura de cada ripa, alternando uma em cima e outra embaixo, e o vão entre as duas primeiras.
# Vistas laterais (esquerda e direita): profundidade de baixo e do aéreo, e as alturas do lado da parede.
# Cortes: vão livre entre prateleiras, vão de cada módulo e profundidades (cotas internas).
# Nada sobreposto: cada fileira de cotas tem a sua distância do móvel.
module ArqLais
  module Marce
    module CotasPlano
      MAX = 800
      MIN_MM = 1.0
      RIPA_MAX = 80.0       # mm: ripa mais larga que isto não é ripa
      FOLGA_FAIXA = 5.0     # mm: blocos mais perto que isto são o mesmo bloco

      module_function

      def dot2(p, v) p[0] * v[0] + p[1] * v[1] end

      # peça nos eixos do braço: s (comprimento), t (profundidade, cresce da frente para trás) e z
      def local(c, b)
        ss = [[c[0], c[1]], [c[3], c[4]]].map { |p| dot2(p, b['u']) }
        ts = [[c[0], c[1]], [c[3], c[4]]].map { |p| dot2(p, b['d']) }
        { 's0' => ss.min, 's1' => ss.max, 't0' => ts.min, 't1' => ts.max, 'z0' => c[2], 'z1' => c[5] }
      end

      def mundo(b, s, t, z)
        [(b['u'][0] * s + b['d'][0] * t).round(2), (b['u'][1] * s + b['d'][1] * t).round(2), z.round(2)]
      end

      def passo(largura, altura)
        ([largura, altura].max * 0.05).clamp(60.0, 200.0).round
      end

      # blocos do móvel na altura (o de baixo, o aéreo…): intervalos de z que se tocam viram um só
      def faixas(lista)
        fx = []
        lista.sort_by { |p| p['z0'] }.each do |p|
          if fx.empty? || p['z0'] > fx[-1]['z1'] + FOLGA_FAIXA
            fx << { 'z0' => p['z0'], 'z1' => p['z1'], 't0' => p['t0'], 't1' => p['t1'] }
          else
            f = fx[-1]
            f['z1'] = [f['z1'], p['z1']].max
            f['t0'] = [f['t0'], p['t0']].min
            f['t1'] = [f['t1'], p['t1']].max
          end
        end
        fx
      end

      def pecas_do_braco(pecas, b)
        r = b['rect']
        pecas.select do |p|
          c = p['c']
          c.is_a?(Array) && c.size == 6 && c[3] > r[0] + 1 && c[0] < r[2] - 1 && c[4] > r[1] + 1 && c[1] < r[3] - 1
        end.map { |p| local(p['c'], b).merge('nome' => p['nome'].to_s) }
      end

      def gaveta?(nome) nome =~ /\AFrente (da )?gaveta/i && nome !~ /interna/i end
      def ripa?(p) p['nome'] =~ /\ARipa/i && p['s1'] - p['s0'] <= RIPA_MAX && p['z1'] - p['z0'] >= 3 * (p['s1'] - p['s0']) end

      # uma cota: a e b são os pontos medidos (mm), off vai dos pontos até a linha da cota
      def cota(vista, tipo, a, b, off)
        { 'vista' => vista, 'tipo' => tipo, 'a' => a, 'b' => b, 'off' => off.map { |v| v.round(2) } }
      end

      def cotas(pecas, plano)
        return [] unless plano.is_a?(Hash) && plano['bracos'].is_a?(Array)
        out = []
        plano['bracos'].each_with_index { |b, bi| out.concat(frontal(pecas, b, bi, plano['bracos'].size > 1)) }
        b0 = plano['bracos'][0]
        if b0
          out.concat(lateral(pecas, b0, :esq))
          out.concat(lateral(pecas, b0, :dir))
        end
        out.concat(cortes(pecas, plano))
        out.reject { |c| dist(c['a'], c['b']) < MIN_MM }.first(MAX)
      end

      # trecho da corrente de alturas: do piso até o móvel, um bloco do móvel ou o vão entre dois blocos
      def tipo_altura(fx, za, zz)
        m = (za + zz) / 2.0
        return 'altura' if fx.any? { |f| m >= f['z0'] && m <= f['z1'] }
        za < fx[0]['z0'] ? 'piso' : 'bancada_aereo'
      end

      def dist(a, b) Math.sqrt((0..2).sum { |i| (a[i] - b[i])**2 }) end

      def vista_frontal(bi, varios) varios ? "frontal#{bi}" : 'frontal' end

      def frontal(pecas, b, bi, varios)
        ps = pecas_do_braco(pecas, b)
        return [] if ps.empty?
        vista = vista_frontal(bi, varios)
        s0 = ps.map { |p| p['s0'] }.min
        s1 = ps.map { |p| p['s1'] }.max
        t0 = ps.map { |p| p['t0'] }.min - 1.0
        zb = ps.map { |p| p['z0'] }.min
        zt = ps.map { |p| p['z1'] }.max
        k = passo(s1 - s0, zt)
        cima = 0
        baixo = 0
        out = []
        horiz = lambda do |tipo, a, lado, nivel, zp|
          zl = lado == :cima ? zt + k * nivel : zb - k * nivel
          out << cota(vista, tipo, mundo(b, a[0], t0, zp), mundo(b, a[1], t0, zp), [0, 0, zl - zp])
        end
        # ripas: uma em cima, outra embaixo
        ripas = []
        ps.select { |p| ripa?(p) }.sort_by { |p| p['s0'] }.each { |p| ripas << p unless ripas.any? { |r| (r['s0'] - p['s0']).abs < 1 } }
        if ripas.size >= 2
          cima += 1
          baixo += 1
          ripas.first(120).each_with_index do |r, i|
            lado = i.even? ? :cima : :baixo
            horiz.call('ripa', [r['s0'], r['s1']], lado, lado == :cima ? cima : baixo, lado == :cima ? r['z1'] : r['z0'])
          end
          v = [ripas[0]['s1'], ripas[1]['s0']]
          horiz.call('vao_ripa', v, :cima, cima, [ripas[0]['z1'], ripas[1]['z1']].min) if v[1] - v[0] >= MIN_MM
        end
        # módulos e largura total embaixo
        mods = (b['modulos'] || []).map { |a, z| [[a, s0].max, [z, s1].min] }.select { |a, z| z - a > MIN_MM }
        if mods.size > 1
          baixo += 1
          mods.each { |a, z| horiz.call('modulo', [a, z], :baixo, baixo, zb) }
        end
        baixo += 1
        horiz.call('largura', [s0, s1], :baixo, baixo, zb)
        # alturas à direita: piso, cada bloco e o vão entre eles (bancada → aéreo); total por fora
        dir = 0
        fx = faixas(ps)
        marcas = []
        marcas << 0.0 if zb > FOLGA_FAIXA
        fx.each { |f| marcas << f['z0'] << f['z1'] }
        marcas = marcas.uniq
        vert = lambda do |tipo, za, zz, s, sinal, nivel|
          out << cota(vista, tipo, mundo(b, s, t0, za), mundo(b, s, t0, zz), b['u'].map { |v| v * sinal * k * nivel } + [0])
        end
        dir += 1
        marcas.each_cons(2) { |za, zz| vert.call(tipo_altura(fx, za, zz), za, zz, s1, 1, dir) }
        if fx.size > 1
          dir += 1
          vert.call('altura_total', zb, zt, s1, 1, dir)
        end
        # gavetas: a altura de cada frente, do lado mais perto do gaveteiro
        meio = (s0 + s1) / 2.0
        colunas = {}
        ps.select { |p| gaveta?(p['nome']) }.each do |p|
          chave = [(p['s0'] / 10).round, (p['s1'] / 10).round]
          (colunas[chave] ||= []) << p
        end
        vistos = []
        esq = 0
        colunas.values.sort_by { |l| l[0]['s0'] }.each do |lista|
          alturas = lista.map { |p| [p['z0'].round(1), p['z1'].round(1)] }.uniq.sort
          next if vistos.include?(alturas)
          vistos << alturas
          if (lista[0]['s0'] + lista[0]['s1']) / 2.0 < meio
            esq += 1
            alturas.each { |za, zz| vert.call('gaveta', za, zz, s0, -1, esq) }
          else
            dir += 1
            alturas.each { |za, zz| vert.call('gaveta', za, zz, s1, 1, dir) }
          end
        end
        out
      end

      # vista lateral do braço 1: profundidade embaixo (e a do aéreo em cima) e as alturas do lado da parede
      def lateral(pecas, b, lado)
        ps = pecas_do_braco(pecas, b)
        return [] if ps.empty?
        vista = lado == :esq ? 'lateral_esq' : 'lateral_dir'
        s = lado == :esq ? ps.map { |p| p['s0'] }.min - 1.0 : ps.map { |p| p['s1'] }.max + 1.0
        t0 = ps.map { |p| p['t0'] }.min
        t1 = ps.map { |p| p['t1'] }.max
        zb = ps.map { |p| p['z0'] }.min
        zt = ps.map { |p| p['z1'] }.max
        k = passo(t1 - t0, zt)
        out = []
        fx = faixas(ps)
        baixo = fx[0]
        out << cota(vista, 'profundidade', mundo(b, s, baixo['t0'], zb), mundo(b, s, baixo['t1'], zb), [0, 0, -k])
        if fx.size > 1
          alto = fx[-1]
          out << cota(vista, 'profundidade_aereo', mundo(b, s, alto['t0'], zt), mundo(b, s, alto['t1'], zt), [0, 0, k])
          if (baixo['t1'] - baixo['t0'] - (t1 - t0)).abs > 1
            out << cota(vista, 'profundidade_total', mundo(b, s, t0, zb), mundo(b, s, t1, zb), [0, 0, -2 * k])
          end
        end
        marcas = []
        marcas << 0.0 if zb > FOLGA_FAIXA
        fx.each { |f| marcas << f['z0'] << f['z1'] }
        marcas = marcas.uniq
        marcas.each_cons(2) do |za, zz|
          out << cota(vista, tipo_altura(fx, za, zz), mundo(b, s, t1, za), mundo(b, s, t1, zz), b['d'].map { |v| v * k } + [0])
        end
        if fx.size > 1
          out << cota(vista, 'altura_total', mundo(b, s, t1, zb), mundo(b, s, t1, zt), b['d'].map { |v| v * 2 * k } + [0])
        end
        out
      end

      # ------------------------------------------------------------ cotas internas nos cortes
      # Corte lateral: o vão livre entre cada prateleira (na frente, por fora), a profundidade no corte
      # embaixo e a das prateleiras mais rasas em cima.
      # Corte frontal: o vão livre de cada módulo embaixo e a largura total; dentro de cada módulo, o vão
      # entre as prateleiras; a altura à direita. As cotas ficam no plano do corte, do lado da câmera.
      VAO_MIN = 30.0       # mm: vão menor que isto não ganha cota
      CHAPA = 40.0         # mm: peça mais fina que isto é chapa

      def interna?(p) p['nome'] !~ /gaveta|corredi|dobradi|puxador|led|fita|perfil/i end

      def horizontal?(p, largo) p['z1'] - p['z0'] <= CHAPA && largo >= 100 && interna?(p) end

      # vãos entre chapas horizontais (intervalos de z que se cobrem viram uma chapa só)
      def vaos_z(hs)
        jz = []
        hs.map { |p| [p['z0'], p['z1']] }.sort.each { |a, z| jz.empty? || a > jz[-1][1] + 1 ? jz << [a, z] : jz[-1][1] = [jz[-1][1], z].max }
        jz.each_cons(2).map { |x, y| [x[1], y[0]] }.select { |a, z| z - a >= VAO_MIN }
      end

      def cortes(pecas, plano)
        out = []
        DetalharPlano.cenas(plano).each do |c|
          ct = c['corte']
          next unless ct && ct['tipo']
          b = plano['bracos'][ct['braco'].to_i]
          next unless b
          ps = pecas_do_braco(pecas, b)
          olhar = c['dir'][0] * b['u'][0] + c['dir'][1] * b['u'][1]
          if ct['tipo'] == 'lateral'
            out.concat(corte_lateral(ps, b, c['cotas'], ct['pos'].to_f, olhar.positive? ? 1 : -1))
          else
            olhar = c['dir'][0] * b['d'][0] + c['dir'][1] * b['d'][1]
            out.concat(corte_frontal(ps, b, c['cotas'], ct['pos'].to_f, olhar.positive? ? 1 : -1))
          end
        end
        out
      end

      def corte_lateral(ps, b, vista, pos, sinal)
        cruza = ps.select { |p| p['s0'] < pos && p['s1'] > pos }
        return [] if cruza.empty?
        s = pos - sinal * 2.0
        t0 = cruza.map { |p| p['t0'] }.min
        t1 = cruza.map { |p| p['t1'] }.max
        zb = cruza.map { |p| p['z0'] }.min
        zt = cruza.map { |p| p['z1'] }.max
        k = passo(t1 - t0, zt - zb)
        out = []
        hs = cruza.select { |p| horizontal?(p, p['t1'] - p['t0']) }
        vaos_z(hs).each { |za, zz| out << cota(vista, 'vao', mundo(b, s, t0, za), mundo(b, s, t0, zz), b['d'].map { |v| -v * k } + [0]) }
        out << cota(vista, 'profundidade', mundo(b, s, t0, zb), mundo(b, s, t1, zb), [0, 0, -k])
        rasas = hs.select { |p| p['t1'] - p['t0'] < t1 - t0 - 5 }.group_by { |p| (p['t1'] - p['t0']).round }
        rasas.keys.sort.reverse.first(2).each_with_index do |prof, i|
          p = rasas[prof].max_by { |q| q['z1'] }
          out << cota(vista, 'profundidade_prateleira', mundo(b, s, p['t0'], p['z1']), mundo(b, s, p['t1'], p['z1']), [0, 0, zt + k * (i + 1) - p['z1']])
        end
        out
      end

      def corte_frontal(ps, b, vista, pos, sinal)
        cruza = ps.select { |p| p['t0'] < pos && p['t1'] > pos }
        return [] if cruza.empty?
        t = pos - sinal * 2.0
        s0 = cruza.map { |p| p['s0'] }.min
        s1 = cruza.map { |p| p['s1'] }.max
        zb = cruza.map { |p| p['z0'] }.min
        zt = cruza.map { |p| p['z1'] }.max
        k = passo(s1 - s0, zt - zb)
        out = []
        vs = cruza.select { |p| p['s1'] - p['s0'] <= CHAPA && p['z1'] - p['z0'] >= (zt - zb) * 0.4 && interna?(p) }
        js = []
        vs.map { |p| [p['s0'], p['s1']] }.sort.each { |a, z| js.empty? || a > js[-1][1] + 1 ? js << [a, z] : js[-1][1] = [js[-1][1], z].max }
        mods = js.each_cons(2).map { |x, y| [x[1], y[0]] }.select { |a, z| z - a >= 100 }
        mods = [[s0, s1]] if mods.empty?
        mods.each { |a, z| out << cota(vista, 'vao_modulo', mundo(b, a, t, zb), mundo(b, z, t, zb), [0, 0, -k]) } if js.size >= 2
        out << cota(vista, 'largura', mundo(b, s0, t, zb), mundo(b, s1, t, zb), [0, 0, -k * (js.size >= 2 ? 2 : 1)])
        out << cota(vista, 'altura', mundo(b, s1, t, zb), mundo(b, s1, t, zt), b['u'].map { |v| v * k } + [0])
        hs = cruza.select { |p| horizontal?(p, p['s1'] - p['s0']) }
        mods.each do |a, z|
          w = z - a
          dentro = hs.select { |p| [p['s1'], z].min - [p['s0'], a].max >= w * 0.5 }
          vaos_z(dentro).each { |za, zz| out << cota(vista, 'vao', mundo(b, a, t, za), mundo(b, a, t, zz), b['u'].map { |v| v * w / 2.0 } + [0]) }
        end
        out
      end

      # ------------------------------------------------------------ conferência (testes e autoteste)

      # cotas da mesma vista na mesma linha que se cobrem (cada fileira tem que ter a sua distância)
      def sobrepostas(lista)
        ruins = []
        lista.group_by { |c| c['vista'] }.each_value do |cs|
          linhas = cs.map do |c|
            a = c['a'].zip(c['off']).map { |p, o| p + o }
            z = c['b'].zip(c['off']).map { |p, o| p + o }
            eixo = (0..2).max_by { |i| (z[i] - a[i]).abs }
            fixo = (0..2).reject { |i| i == eixo }.map { |i| a[i].round }
            [c, eixo, fixo, [a[eixo], z[eixo]].min, [a[eixo], z[eixo]].max]
          end
          linhas.combination(2).each do |x, y|
            next unless x[1] == y[1] && x[2] == y[2]
            ruins << [x[0], y[0]] if [x[4], y[4]].min - [x[3], y[3]].max > 1
          end
        end
        ruins
      end
    end
  end
end
