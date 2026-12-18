# planê.mob — pranchas do M01 no LayOut.
# A diagramação (que cena vai em que folha, em que escala e onde) é só matemática, em mm de papel,
# e é testada fora do SketchUp. A montagem do arquivo .layout usa a API do LayOut que vem no
# SketchUp (Layout::Document): não abre o LayOut nem mexe no modelo; o .layout fica ao lado do M01.
#
# - Folha A3 deitada, margem de 10 mm e faixa de título embaixo (só código e nome do móvel: nada de
#   carimbo, cliente ou endereço).
# - Folha 1: as vistas (frontal, laterais e superior); folhas seguintes: os cortes; última: isométrica.
# - Todas as vistas da folha na mesma escala (a maior que couber: 1:10, 1:20, 1:25, 1:50…).
module ArqLais
  module Marce
    module PranchasLayout
      PAPEL = [420.0, 297.0].freeze   # A3 deitada, mm
      MARGEM = 10.0
      TITULO = 16.0                   # faixa de título embaixo
      LEGENDA = 7.0                   # espaço do nome da vista embaixo de cada uma
      ESPACO = 8.0                    # entre as vistas
      ESCALAS = [5, 10, 20, 25, 50, 75, 100, 200].freeze
      FOLGA = 1.12                    # o texto das cotas passa um pouco das linhas

      module_function

      def area
        [PAPEL[0] - 2 * MARGEM, PAPEL[1] - 2 * MARGEM - TITULO]
      end

      # tamanho (mm do modelo) do que a cena mostra: o móvel e as linhas das cotas dela, no plano da vista
      def tamanho_cena(cena, caixa, cotas)
        dir = cena['dir']
        cima = cena['cima']
        dir_n = norm(dir)
        cima_n = norm(cima)
        dir_ = norm(cruz(dir_n, cima_n)) # para a direita de quem olha
        cima_n = norm(cruz(dir_, dir_n))   # o cima de verdade da tela (na isométrica o "cima" pedido é inclinado)
        pts = []
        [0, 3].each { |i| [1, 4].each { |j| [2, 5].each { |k| pts << [caixa[i], caixa[j], caixa[k]] } } }
        cotas.each do |c|
          pts << c['a'] << c['b']
          pts << c['a'].zip(c['off']).map { |x, o| x + o }
          pts << c['b'].zip(c['off']).map { |x, o| x + o }
        end
        xs = pts.map { |p| esc(p, dir_) }
        ys = pts.map { |p| esc(p, cima_n) }
        [(xs.max - xs.min) * FOLGA, (ys.max - ys.min) * FOLGA]
      end

      def norm(v)
        l = Math.sqrt(v.sum { |x| x * x })
        l.zero? ? [0.0, 0.0, 1.0] : v.map { |x| x / l }
      end

      def cruz(a, b) [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]] end
      def esc(a, b) a[0] * b[0] + a[1] * b[1] + a[2] * b[2] end

      # arruma as vistas em fileiras; devolve as posições (mm de papel) ou nil se não couber
      def arrumar(itens, escala)
        lw, lh = area
        y = 0.0
        x = 0.0
        alt_fileira = 0.0
        pos = []
        itens.each do |it|
          w = it['w'] / escala
          h = it['h'] / escala + LEGENDA
          return nil if w > lw || h > lh
          if x.positive? && x + w > lw
            y += alt_fileira + ESPACO
            x = 0.0
            alt_fileira = 0.0
          end
          pos << it.merge('x' => x, 'y' => y, 'pw' => w, 'ph' => h - LEGENDA)
          x += w + ESPACO
          alt_fileira = [alt_fileira, h].max
        end
        return nil if y + alt_fileira > lh
        # centraliza o conjunto na área
        larg = pos.group_by { |p| p['y'] }.values.map { |f| f.sum { |p| p['pw'] } + ESPACO * (f.size - 1) }.max || 0
        dx = (lw - larg) / 2.0
        dy = (lh - (y + alt_fileira)) / 2.0
        pos.map { |p| p.merge('x' => (MARGEM + dx + p['x']).round(1), 'y' => (MARGEM + dy + p['y']).round(1), 'pw' => p['pw'].round(1), 'ph' => p['ph'].round(1)) }
      end

      # a maior escala em que tudo cabe numa folha; nil se nem na menor
      def escala_para(itens)
        ESCALAS.each do |e|
          pos = arrumar(itens, e.to_f)
          return [e, pos] if pos
        end
        nil
      end

      # Todas as vistas do grupo numa folha, na maior escala que couber (até 1:50). Se não couberem,
      # divide em folhas, todas na mesma escala (a que serve para a maior vista do grupo), cada folha
      # com quantas vistas couberem, na ordem das cenas.
      def folhas_de(titulo, itens)
        return [] if itens.empty?
        # todas numa folha só, se a escala não passar de 1:50
        junto = escala_para(itens)
        return [{ 'titulo' => titulo, 'escala' => junto[0], 'itens' => junto[1] }] if junto && junto[0] <= 50
        e = itens.map { |it| (escala_para([it]) || [ESCALAS[-1]])[0] }.max
        out = []
        atual = []
        itens.each do |it|
          if atual.empty? || arrumar(atual + [it], e.to_f)
            atual << it
          else
            out << atual
            atual = [it]
          end
        end
        out << atual
        out.map { |l| { 'titulo' => titulo, 'escala' => e, 'itens' => arrumar(l, e.to_f) || [] } }
      end

      # cenas: [{ 'nome', 'indice', 'tipo' => 'vista'|'corte'|'iso', 'w', 'h' }] (mm do modelo)
      def diagramar(cenas)
        vistas = cenas.select { |c| c['tipo'] == 'vista' }
        cortes = cenas.select { |c| c['tipo'] == 'corte' }
        isos = cenas.select { |c| c['tipo'] == 'iso' }
        out = folhas_de('vistas', vistas) + folhas_de('cortes', cortes)
        isos.each do |c|
          lw, lh = area
          k = [(lw * 0.8) / c['w'], (lh * 0.8 - LEGENDA) / c['h']].min
          w = c['w'] * k
          h = c['h'] * k
          out << { 'titulo' => 'isométrica', 'escala' => nil,
                   'itens' => [c.merge('x' => (MARGEM + (lw - w) / 2).round(1), 'y' => (MARGEM + (lh - h - LEGENDA) / 2).round(1), 'pw' => w.round(1), 'ph' => h.round(1))] }
        end
        out
      end

      # nome da vista para a legenda (sem o número da cena): "vista frontal · 1:20"
      def legenda(nome, escala)
        n = nome.to_s.sub(/\A\d+ /, '').split(' · ').reject { |x| x =~ /\d+ cm\z|\Ano meio|\Amódulo/ }.join(' · ').downcase
        escala ? "#{n} · 1:#{escala}" : n
      end

      # ------------------------------------------------------------ montagem no LayOut (SketchUp)
      def disponivel?
        defined?(Layout::Document) && defined?(Layout::SketchUpModel) ? true : false
      end

      def pol(mm) mm / 25.4 end

      # monta e salva o .layout; folhas vem do diagramar. Devolve o caminho salvo.
      def montar(skp, destino, titulo, folhas)
        doc = Layout::Document.new
        info = doc.page_info
        info.width = pol(PAPEL[0])
        info.height = pol(PAPEL[1])
        info.top_margin = info.bottom_margin = info.left_margin = info.right_margin = pol(MARGEM) if info.respond_to?(:top_margin=)
        camada = doc.layers[0]
        folhas.each_with_index do |f, i|
          pg = i.zero? ? doc.pages[0] : doc.pages.add
          pg.name = "#{format('%02d', i + 1)} #{f['titulo']}" if pg.respond_to?(:name=)
          f['itens'].each do |it|
            caixa = Geom::Bounds2d.new(pol(it['x']), pol(it['y']), pol(it['pw']), pol(it['ph']))
            vp = Layout::SketchUpModel.new(skp, caixa)
            vp.current_scene = it['indice']
            vp.render_mode = Layout::SketchUpModel::HYBRID_RENDER if vp.respond_to?(:render_mode=)
            vp.display_background = false if vp.respond_to?(:display_background=)
            if f['escala']
              vp.preserve_scale_on_resize = true if vp.respond_to?(:preserve_scale_on_resize=)
              vp.scale = 1.0 / f['escala']
            end
            doc.add_entity(vp, camada, pg)
            txt = Layout::FormattedText.new(legenda(it['nome'], f['escala']), Geom::Point2d.new(pol(it['x']), pol(it['y'] + it['ph'] + 2)), Layout::FormattedText::ANCHOR_TYPE_TOP_LEFT)
            doc.add_entity(txt, camada, pg)
          end
          rot = "#{titulo} · #{f['titulo']} · folha #{i + 1} de #{folhas.size}"
          t = Layout::FormattedText.new(rot, Geom::Point2d.new(pol(MARGEM), pol(PAPEL[1] - MARGEM - TITULO / 2)), Layout::FormattedText::ANCHOR_TYPE_CENTER_LEFT)
          doc.add_entity(t, camada, pg)
          marca = Layout::FormattedText.new('laís 3d · planê.mob', Geom::Point2d.new(pol(PAPEL[0] - MARGEM), pol(PAPEL[1] - MARGEM - TITULO / 2)), Layout::FormattedText::ANCHOR_TYPE_CENTER_RIGHT)
          doc.add_entity(marca, camada, pg)
        end
        doc.save(destino)
        destino
      end
    end
  end
end
