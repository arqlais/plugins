# planê.mob — detalhamento: separa os móveis do M00 em arquivos M01, M02… (marmoraria P01, P02…)
# e cria as cenas de detalhamento (vistas e cortes) quando o arquivo gerado abre.
#
# - O arquivo sai do "salvar como" de um envoltório com o móvel inteiro dentro (o M00 não é fechado e o móvel continua editável no M01).
# - Tudo o que muda no M00 (nome do móvel e o vínculo) fica numa operação só; se algo der errado,
#   a operação é desfeita, os arquivos novos são apagados e os substituídos voltam como estavam.
# - O vínculo guarda o código e o nome do arquivo (não o caminho inteiro): a pasta do cliente pode
#   mudar de lugar ou de computador que o vínculo continua.
# - As cenas só se criam sozinhas nos arquivos que esta função gerou neste computador (lista nas
#   preferências do SketchUp), um instante depois de abrir: nunca no meio do aviso de abertura.
require File.join(ArqLais::Marce::PASTA, 'detalhar_plano')
require File.join(ArqLais::Marce::PASTA, 'cotas')
require File.join(ArqLais::Marce::PASTA, 'pranchas_layout')

module ArqLais
  module Marce
    module Detalhar
      DICT_D = 'marce_detalhe'.freeze
      PREF = 'ArqLais_Marce_Detalhar'.freeze
      LIMITE = 15
      # o gerador antigo (plugin à parte) gravava aqui: os M00 feitos com ele continuam ligados
      DICT_ANTIGO = 'lavi_marcenaria'.freeze
      MARMORARIA = /pedra|granito|m[aá]rmore|quartzo|marmoraria|silestone|dekton|nanoglass|travertino|quartzito/i.freeze

      module_function

      # ------------------------------------------------------------ nomes, pastas e números

      def normaliza(caminho)
        File.expand_path(caminho.to_s).tr('\\', '/').downcase
      end

      def limpa_nome(nome)
        n = nome.to_s.sub(/\A\s*[MP]\d{2,3}\s*[-–·]\s*/i, '')
        n = n.gsub(/[\\\/:*?"<>|\x00-\x1f]/, '').gsub(/\s+/, ' ').strip.sub(/[. ]+\z/, '')
        n = n[0, 80].strip
        n.empty? ? 'Móvel' : n
      end

      def nome_padrao(inst)
        spec = Util.movel_de(inst) ? (Util.ler_json(inst.get_attribute(DICT, 'spec') || '{}') || {}) : {}
        n = spec['nome'].to_s.strip
        n = inst.name.to_s.strip if n.empty?
        if n.empty? && inst.respond_to?(:definition)
          d = inst.definition.name.to_s
          n = d unless d =~ /\A(Grupo|Group|Componente|Component)\s*#?\d*\z/i
        end
        limpa_nome(n)
      end

      def codigo_spec(inst)
        return nil unless Util.movel_de(inst)
        c = (Util.ler_json(inst.get_attribute(DICT, 'spec') || '{}') || {})['codigo'].to_s.strip.upcase
        c =~ /\AM\d{2,3}\z/ ? c : nil
      rescue StandardError
        nil
      end

      def codigo(tipo, n) format('%s%02d', tipo, n) end

      def codigo_de_arquivo(nome)
        m = File.basename(nome.to_s) =~ /\A([MP])(\d{2,3})(?=\D|\z)/i
        m ? Regexp.last_match(1).upcase + Regexp.last_match(2) : nil
      end

      # M fica com o M00; P vai para a pasta Marmoraria (ao lado da pasta do M00 ou dentro dela), se existir
      def destino(model, tipo)
        base = File.dirname(model.path.to_s)
        return base unless tipo == 'P'
        [File.join(File.dirname(base), 'Marmoraria'), File.join(base, 'Marmoraria')].each do |d|
          return d if File.directory?(d)
        end
        base
      end

      # .skp da pasta (sem Dir.glob: pastas com [ ] ou { } no nome quebram o glob)
      def skps(pasta)
        Dir.entries(pasta, encoding: 'UTF-8').select { |f| f =~ /\.skp\z/i && File.file?(File.join(pasta, f)) }
      rescue StandardError
        []
      end

      def arquivos_com(lista, cod)
        lista.select { |f| codigo_de_arquivo(f) == cod }
      end

      def maior_numero(lista, tipo)
        lista.map { |f| (c = codigo_de_arquivo(f)) && c[0] == tipo ? c[1..-1].to_i : 0 }.max || 0
      end

      # arquivo já gerado para este móvel (caminho completo) ou nil
      def vinculado(model, inst, tipo)
        cod = inst.get_attribute(DICT_D, 'codigo').to_s
        arq = inst.get_attribute(DICT_D, 'arquivo').to_s
        if cod.empty?
          antigo = inst.get_attribute(DICT_ANTIGO, 'arquivo').to_s
          arq = File.basename(antigo.tr('\\', '/')) unless antigo.empty?
          cod = codigo_de_arquivo(arq).to_s
        end
        return nil if cod.empty? || cod[0] != tipo
        pasta = destino(model, tipo)
        direto = File.join(pasta, arq)
        return direto if !arq.empty? && File.file?(direto)
        achados = arquivos_com(skps(pasta), cod)
        achados.size == 1 ? File.join(pasta, achados[0]) : nil
      end

      # grupos e componentes selecionados (cada um vira um arquivo)
      def alvos(model)
        return [] unless model
        model.selection.to_a.select { |e| (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e.valid? }
      end

      def tem_alvo?(model)
        model.selection.any? { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
      rescue StandardError
        false
      end

      # O que vai sair de cada móvel: código, nome e se atualiza um arquivo que já existe.
      # Móvel da planê.mob fica com o código dele (M03 → M03 - Nome.skp) quando o número está livre na pasta;
      # os outros pegam o próximo número livre, sem repetir código de móvel da planê.mob do projeto.
      def plano(model, insts, tipo, atualizar, nomes = {})
        pasta = destino(model, tipo)
        lista = skps(pasta)
        maior = maior_numero(lista, tipo)
        reservados = {}
        if tipo == 'M'
          Util.moveis_do_modelo(model).each do |g|
            c = codigo_spec(g)
            reservados[c] = g if c
          end
        end
        lote = {}
        insts.map do |inst|
          id = inst.persistent_id.to_s
          nome = limpa_nome(nomes[id].to_s.strip.empty? ? nome_padrao(inst) : nomes[id])
          antigo = vinculado(model, inst, tipo)
          cod = nil
          atualiza = false
          if antigo && atualizar
            c = codigo_de_arquivo(antigo)
            unless lote[c]
              cod = c
              atualiza = true
            end
          end
          unless cod
            c = tipo == 'M' ? codigo_spec(inst) : nil
            livre = c && !lote[c] && arquivos_com(lista, c).empty?
            cod = c if livre
          end
          unless cod
            n = maior + 1
            n += 1 while lote[codigo(tipo, n)] || (reservados[codigo(tipo, n)] && reservados[codigo(tipo, n)] != inst) || !arquivos_com(lista, codigo(tipo, n)).empty?
            maior = n
            cod = codigo(tipo, n)
          end
          lote[cod] = true
          { inst: inst, id: id, codigo: cod, nome: nome, arquivo: "#{cod} - #{nome}.skp",
            caminho: File.join(pasta, "#{cod} - #{nome}.skp"), antigo: (atualiza ? antigo : nil), atualiza: atualiza,
            vinculo: antigo ? File.basename(antigo) : nil }
        end
      end

      # ------------------------------------------------------------ gerar

      def erro(msg) { 'ok' => false, 'msg' => msg } end

      # Salva o móvel inteiro (o grupo com os dados da planê.mob), e não só o que tem dentro dele:
      # assim o M01 continua editável pela planê.mob. O envoltório temporário sai do M00 logo depois.
      def salvar_com_movel(model, inst, destino, nome)
        ents = model.active_entities
        copia = inst.is_a?(Sketchup::Group) ? inst.copy : ents.add_instance(inst.definition, inst.transformation)
        (inst.attribute_dictionaries || []).each do |dic|
          dic.each_pair { |k, v| copia.set_attribute(dic.name, k, v) }
        end
        copia.name = nome
        copia.material = inst.material
        copia.layer = inst.layer
        envolve = ents.add_group(copia)
        interno = envolve.entities.find { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
        interno.transformation = Geom::Transformation.new if interno # eixos do móvel = eixos do arquivo
        envolve.definition.save_as(destino)
      ensure
        if envolve && envolve.valid?
          envolve.erase!
        elsif copia && copia.valid?
          copia.erase!
        end
      end

      def gerar(model, op)
        return erro('Salve o M00 primeiro (na pasta de marcenaria do cliente): os M01, M02… são criados na mesma pasta.') if model.path.to_s.empty?
        insts = alvos(model)
        return erro('Selecione o móvel (grupo ou componente) que vai virar arquivo. Pode selecionar vários de uma vez.') if insts.empty?
        return erro("Selecione no máximo #{LIMITE} móveis por vez.") if insts.size > LIMITE
        tipo = op['tipo'] == 'P' ? 'P' : 'M'
        pasta = destino(model, tipo)
        return erro("Não achei a pasta #{pasta}.") unless File.directory?(pasta)
        itens = plano(model, insts, tipo, op['atualizar'] != false, op['nomes'].is_a?(Hash) ? op['nomes'] : {})
        if itens.any? { |it| normaliza(it[:caminho]) == normaliza(model.path) }
          return erro('Um dos nomes daria o mesmo arquivo deste M00. Troque o nome do móvel.')
        end

        movidos = []   # [final, backup_ou_nil]
        temps = []
        model.start_operation('planê.mob: gerar arquivos do móvel', true)
        begin
          # 1. salva cada móvel num arquivo temporário (nada muda no M00 ainda)
          itens.each_with_index do |it, i|
            tmp = File.join(pasta, "~planemob-#{Process.pid}-#{i}.skp")
            File.delete(tmp) if File.exist?(tmp)
            temps << tmp
            salvar_com_movel(model, it[:inst], tmp, "#{it[:codigo]} - #{it[:nome]}")
            raise "não consegui salvar #{it[:arquivo]}" unless File.file?(tmp) && File.size(tmp) > 0
            it[:tmp] = tmp
          end
          # 2. põe os arquivos no lugar (o que for substituído fica guardado até o fim)
          itens.each do |it|
            [it[:caminho], it[:antigo]].compact.uniq { |c| normaliza(c) }.each do |c|
              next unless File.exist?(c)
              bak = c + '.planemob-antes'
              File.delete(bak) if File.exist?(bak)
              File.rename(c, bak)
              movidos << [c, bak]
            end
            File.rename(it[:tmp], it[:caminho])
            movidos << [it[:caminho], nil] unless movidos.any? { |m| normaliza(m[0]) == normaliza(it[:caminho]) }
            temps.delete(it[:tmp])
          end
          # 3. renomeia o móvel no M00 e guarda o vínculo
          itens.each do |it|
            inst = it[:inst]
            inst.name = "#{it[:codigo]} - #{it[:nome]}"
            inst.set_attribute(DICT_D, 'codigo', it[:codigo])
            inst.set_attribute(DICT_D, 'arquivo', it[:arquivo])
            inst.set_attribute(DICT_D, 'tipo', tipo)
            inst.set_attribute(DICT_D, 'nome', it[:nome])
          end
          model.commit_operation
        rescue StandardError => e
          model.abort_operation
          desfazer_arquivos(movidos, temps)
          return erro("Não deu para gerar: #{e.message}. Nada mudou no M00 nem na pasta.")
        end
        # deu certo: apaga as cópias de segurança e marca os arquivos para as cenas
        movidos.each { |_c, bak| File.delete(bak) if bak && File.exist?(bak) rescue nil }
        salvar_pendentes(pendentes + itens.map { |it| normaliza(it[:caminho]) })
        @ultimos = itens.map { |it| it[:caminho] }
        novos = itens.count { |it| !it[:atualiza] }
        partes = []
        partes << "#{novos} arquivo(s) novo(s)" if novos > 0
        partes << "#{itens.size - novos} atualizado(s)" if novos < itens.size
        { 'ok' => true, 'msg' => partes.join(' e ') + '. Ao abrir cada um, as 7 cenas de detalhamento são criadas sozinhas.',
          'arquivos' => itens.map { |it| { 'codigo' => it[:codigo], 'arquivo' => it[:arquivo], 'atualizado' => it[:atualiza] } } }
      rescue StandardError => e
        erro("Não deu para gerar: #{e.message}")
      end

      def desfazer_arquivos(movidos, temps)
        movidos.reverse_each do |final, bak|
          begin
            if bak
              File.delete(final) if File.exist?(final)
              File.rename(bak, final) if File.exist?(bak)
            elsif File.exist?(final)
              File.delete(final)
            end
          rescue StandardError
            nil
          end
        end
        temps.each { |t| File.delete(t) if File.exist?(t) rescue nil }
      end

      # salva o M00 e abre o arquivo gerado (o SketchUp troca de arquivo: por isso o M00 é salvo antes)
      def abrir_gerado(model, i)
        caminho = (@ultimos || [])[i.to_i]
        return erro('Gere o arquivo primeiro.') unless caminho && File.file?(caminho)
        if model.modified?
          return erro('Não consegui salvar o M00. Salve com Ctrl+S e tente de novo.') unless model.save
        end
        UI.start_timer(0.2, false) { Sketchup.open_file(caminho) }
        { 'ok' => true, 'msg' => "Abrindo #{File.basename(caminho)}…" }
      rescue StandardError => e
        erro("Não deu para abrir: #{e.message}")
      end

      # ------------------------------------------------------------ cenas de detalhamento

      def nosso?(e)
        e.get_attribute(DICT_D, 'cena') || e.get_attribute(DICT_ANTIGO, 'lavi_cena')
      end

      def cortes(model)
        model.entities.grep(Sketchup::SectionPlane).select { |s| nosso?(s) }
      end

      def cenas_feitas(model)
        model.pages.to_a.select { |p| nosso?(p) }
      end

      def apagar_cenas(model)
        cenas_feitas(model).each { |p| model.pages.erase(p) }
        velhos = cortes(model)
        model.entities.erase_entities(velhos) unless velhos.empty?
      end

      def vetor(a) Geom::Vector3d.new(a[0].to_f, a[1].to_f, a[2].to_f).normalize end

      def nome_livre(model, nome)
        return nome unless model.pages[nome]
        n = "#{nome} (planê.mob)"
        k = 2
        while model.pages[n]
          n = "#{nome} (planê.mob #{k})"
          k += 1
        end
        n
      end

      # ------------------------------------------------------------ plano de vistas e cortes deste móvel

      # caixa (mm, coordenadas do modelo) de cada peça: componentes/grupos sem grupos dentro e faces soltas
      def caixas(model)
        pecas(model).map { |p| p['c'] }
      end

      # peças com nome (para as cotas: frentes de gaveta, ripas…) e caixa em mm
      def pecas(model)
        out = []
        max = DetalharPlano::MAX_CAIXAS
        visitar = lambda do |ents, tr|
          ents.each do |e|
            break if out.size >= max
            next if e.respond_to?(:hidden?) && e.hidden?
            if e.is_a?(Sketchup::Face)
              c = caixa_mm(e.bounds, tr)
              out << { 'nome' => '', 'c' => c } if c
            elsif e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
              t = tr * e.transformation
              dents = e.definition.entities
              if dents.any? { |x| x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance) }
                visitar.call(dents, t)
              else
                bb = e.definition.bounds
                c = bb.empty? ? nil : caixa_mm(bb, t)
                out << { 'nome' => nome_peca(e), 'c' => c } if c
              end
            end
          end
        end
        visitar.call(model.entities, Geom::Transformation.new)
        out
      end

      def nome_peca(e)
        n = e.get_attribute(DICT, 'peca').to_s
        n = e.name.to_s if n.empty?
        n = e.definition.name.to_s if n.empty? && e.respond_to?(:definition)
        n
      rescue StandardError
        ''
      end

      def caixa_mm(bb, t)
        pts = (0..7).map { |i| bb.corner(i).transform(t) }
        xs = pts.map { |q| q.x.to_mm }
        ys = pts.map { |q| q.y.to_mm }
        zs = pts.map { |q| q.z.to_mm }
        [xs.min, ys.min, zs.min, xs.max, ys.max, zs.max]
      rescue StandardError
        nil
      end

      def plano_guardado(model)
        v = Util.ler_json(model.get_attribute(DICT_D, 'plano').to_s)
        v.is_a?(Hash) ? v : nil
      rescue StandardError
        nil
      end

      # automático + o que a pessoa ajustou neste arquivo (se o móvel não mudou de tamanho)
      def plano_movel(model, ajuste = nil)
        auto = DetalharPlano.analisar(caixas(model))
        return nil unless auto
        ajuste ||= plano_guardado(model)
        if ajuste.is_a?(Hash)
          igual = ajuste['caixa'].is_a?(Array) && ajuste['caixa'].size == 6 && ajuste['caixa'].zip(auto['caixa']).all? { |x, y| (x.to_f - y).abs < 2 }
          auto = DetalharPlano.ajustar(auto, ajuste) if igual
        end
        auto
      end

      # inverter cortes vale daqui para a frente também (se o lado padrão estiver errado neste SketchUp)
      def sentido
        Sketchup.read_default(PREF, 'cortes_invertidos', false) ? -1 : 1
      end

      # As cenas paralelas do plano deste móvel: vistas de cada braço, um corte lateral no meio de cada
      # módulo, um corte frontal por braço (e de trás, se a frente é dos dois lados), superior e isométrica.
      # O corte tem a normal no sentido do olhar da câmera: a metade entre a câmera e o plano some.
      def criar_cenas(model, auto: false, ajuste: nil, operacao: true)
        bb = model.bounds
        return erro('Este arquivo está vazio.') if bb.empty?
        pl = plano_movel(model, ajuste)
        return erro('Não achei as peças do móvel neste arquivo.') unless pl
        lista = DetalharPlano.cenas(pl)
        ents = model.entities
        view = model.active_view
        camera_antes = view.camera
        model.start_operation('planê.mob: cenas de detalhamento', true) if operacao
        begin
          apagar_cenas(model)
          apagar_cotas(model)
          ncotas = por_cotas(model, pl)
          bb = model.bounds
          centro = bb.center
          dist = [bb.diagonal * 3, 1000.mm].max
          planos = {}
          ents.active_section_plane = nil
          ro = model.rendering_options
          ro['DisplaySectionPlanes'] = false
          ro['DisplaySectionCuts'] = true
          primeira = nil
          lista.each do |c|
            sp = nil
            if c['corte']
              k = c['corte']['ponto'].map { |v| v.round(1) } + c['corte']['normal'].map { |v| v.round(3) }
              sp = planos[k]
              unless sp
                pt = Geom::Point3d.new(*c['corte']['ponto'].map { |v| v.to_f.mm })
                n = vetor(c['corte']['normal'].map { |v| v * sentido })
                sp = ents.add_section_plane([pt, n])
                sp.name = c['corte']['nome'] if sp.respond_to?(:name=)
                sp.symbol = c['corte']['simbolo'] if sp.respond_to?(:symbol=)
                sp.set_attribute(DICT_D, 'cena', true)
                planos[k] = sp
              end
            end
            d = vetor(c['dir'])
            cam = Sketchup::Camera.new(centro.offset(d.reverse, dist), centro, vetor(c['cima']))
            cam.perspective = false
            ents.active_section_plane = sp
            mostrar_cotas_no_modelo(model, c['cotas'])
            view.camera = cam
            view.zoom_extents
            pg = model.pages.add(nome_livre(model, c['nome']))
            pg.use_camera = true if pg.respond_to?(:use_camera=)
            pg.use_section_planes = true
            pg.use_rendering_options = true
            pg.set_attribute(DICT_D, 'cena', true)
            pg.set_attribute(DICT_D, 'cotas', c['cotas'].to_s)
            cotas_da_cena(model, pg, c['cotas'])
            primeira ||= pg
          end
          ents.active_section_plane = nil
          mostrar_cotas_no_modelo(model, lista.first && lista.first['cotas'])
          guardar = { 'caixa' => pl['caixa'], 'dois_lados' => pl['dois_lados'], 'cortes' => pl['cortes'] }
          model.set_attribute(DICT_D, 'plano', Util.json(guardar))
          model.pages.selected_page = primeira if primeira
          model.commit_operation if operacao
        rescue StandardError => e
          model.abort_operation if operacao
          begin
            view.camera = camera_antes
          rescue StandardError
            nil
          end
          return erro("Não deu para criar as cenas: #{e.message}")
        end
        model.save if auto && !model.path.to_s.empty?
        nc = lista.count { |c| c['corte'] }
        forma = pl['bracos'].size > 1 ? 'móvel em L' : 'móvel reto'
        cot = ncotas.positive? ? ", #{ncotas} cotas no móvel" : ''
        { 'ok' => true, 'msg' => "#{lista.size} cenas criadas (#{forma}, #{nc} corte(s)#{cot})" + (auto ? ' e arquivo salvo' : '') + '. Se algum corte mostrar o lado errado, use inverter cortes.' }
      rescue StandardError => e
        erro("Não deu para criar as cenas: #{e.message}")
      end

      # ------------------------------------------------------------ cotas no móvel
      # As cotas ficam no modelo (aparecem no LayOut como parte da vista, na escala certa), cada vista
      # e cada corte na sua etiqueta; cada cena mostra só as cotas dela (a isométrica fica sem cotas).

      ROTULO_COTAS = { 'lateral_esq' => 'lateral esquerda', 'lateral_dir' => 'lateral direita' }.freeze

      def nome_tag_cotas(chave)
        r = ROTULO_COTAS[chave]
        r ||= "corte #{Regexp.last_match(1)}" if chave =~ /\Acorte_(\w+)\z/
        r ||= chave =~ /\Afrontal(\d+)\z/ ? "vista frontal · braço #{Regexp.last_match(1).to_i + 1}" : 'vista frontal'
        "planê.mob · cotas #{r}"
      end

      def tags_cotas(model)
        model.layers.select { |l| l.get_attribute(DICT_D, 'cotas') }
      end

      def cotas_feitas(model)
        model.entities.grep(Sketchup::Dimension).select { |d| d.get_attribute(DICT_D, 'cota') }
      end

      def apagar_cotas(model)
        velhas = cotas_feitas(model)
        model.entities.erase_entities(velhas) unless velhas.empty?
      end

      # põe as cotas do plano no modelo; devolve quantas
      def por_cotas(model, pl)
        lista = CotasPlano.cotas(pecas(model), pl)
        ents = model.entities
        tags = {}
        lista.each do |c|
          tag = tags[c['vista']] ||= begin
            l = model.layers[nome_tag_cotas(c['vista'])] || model.layers.add(nome_tag_cotas(c['vista']))
            l.set_attribute(DICT_D, 'cotas', c['vista'])
            l
          end
          a = Geom::Point3d.new(*c['a'].map { |v| v.to_f.mm })
          b = Geom::Point3d.new(*c['b'].map { |v| v.to_f.mm })
          v = Geom::Vector3d.new(*c['off'].map { |x| x.to_f.mm })
          d = ents.add_dimension_linear(a, b, v)
          next unless d
          d.layer = tag
          d.set_attribute(DICT_D, 'cota', c['tipo'])
        end
        lista.size
      end

      # chave das cotas de uma cena (as cenas de versões antigas não guardavam: sai do nome)
      def chave_cena(pg)
        k = pg.get_attribute(DICT_D, 'cotas')
        return k.to_s unless k.nil?
        n = pg.name.to_s.sub(/\A\d+ /, '')
        return (n =~ /braço (\d+)/ ? "frontal#{Regexp.last_match(1).to_i - 1}" : 'frontal') if n.start_with?('Vista frontal')
        return 'lateral_esq' if n.start_with?('Vista lateral esquerda')
        return 'lateral_dir' if n.start_with?('Vista lateral direita')
        return "corte_#{Regexp.last_match(1)}" if n =~ /\ACorte (?:lateral|frontal) ([A-Z]+)\b/
        ''
      end

      def cotas_da_cena(model, pg, chave)
        pg.use_hidden_layers = true if pg.respond_to?(:use_hidden_layers=)
        tags_cotas(model).each { |l| pg.set_visibility(l, l.get_attribute(DICT_D, 'cotas') == chave.to_s) }
      end

      def mostrar_cotas_no_modelo(model, chave)
        tags_cotas(model).each { |l| l.visible = l.get_attribute(DICT_D, 'cotas') == chave.to_s }
      end

      # refaz só as cotas (o móvel mudou depois das cenas): as cenas ficam e passam a mostrar as cotas novas
      def cotar(model)
        pl = plano_movel(model)
        return erro('Não achei as peças do móvel neste arquivo.') unless pl
        model.start_operation('planê.mob: cotas do móvel', true)
        begin
          apagar_cotas(model)
          n = por_cotas(model, pl)
          sel = model.pages.selected_page
          cenas_feitas(model).each { |pg| cotas_da_cena(model, pg, chave_cena(pg)) }
          mostrar_cotas_no_modelo(model, sel && nosso?(sel) ? chave_cena(sel) : 'frontal')
          model.commit_operation
          return erro('Não achei o que cotar neste móvel.') if n.zero?
          extra = cenas_feitas(model).empty? ? ' Crie as cenas para cada vista mostrar só as cotas dela.' : ''
          { 'ok' => true, 'msg' => "#{n} cotas no móvel.#{extra} No LayOut, atualize a referência do arquivo." }
        rescue StandardError => e
          model.abort_operation
          erro("Não deu para cotar: #{e.message}")
        end
      end

      # ------------------------------------------------------------ pranchas no LayOut

      # o que a montagem precisa de cada cena da planê.mob: índice, tipo e tamanho (mm do modelo)
      def cenas_para_pranchas(model)
        pl = plano_movel(model)
        return [] unless pl
        cot = CotasPlano.cotas(pecas(model), pl)
        todas = model.pages.to_a
        cenas_feitas(model).map do |pg|
          k = chave_cena(pg)
          tipo = if k.start_with?('corte_') then 'corte'
                 elsif pg.name.to_s =~ /isom[eé]trica/i then 'iso'
                 else 'vista'
                 end
          cam = pg.camera
          c = { 'dir' => cam.direction.to_a, 'cima' => (cam.respond_to?(:yaxis) ? cam.yaxis : cam.up).to_a }
          w, h = PranchasLayout.tamanho_cena(c, pl['caixa'], k.empty? ? [] : cot.select { |x| x['vista'] == k })
          { 'nome' => pg.name.to_s, 'indice' => todas.index(pg) + 1, 'tipo' => tipo, 'w' => w, 'h' => h }
        end
      end

      def destino_layout(model)
        base = File.join(File.dirname(model.path), File.basename(model.path, '.*'))
        caminho = "#{base}.layout"
        n = 2
        while File.exist?(caminho)
          caminho = "#{base} (#{n}).layout"
          n += 1
        end
        caminho
      end

      # Monta as pranchas num .layout novo ao lado do M01 (nunca escreve por cima de um que já existe).
      # O arquivo precisa estar salvo com as cenas: o LayOut lê as cenas do .skp.
      def pranchas(model)
        return erro('O LayOut não está disponível neste SketchUp.') unless PranchasLayout.disponivel?
        return erro('Salve o arquivo do móvel antes.') if model.path.to_s.empty?
        return erro('Crie as cenas de detalhamento antes (elas viram as vistas das pranchas).') if cenas_feitas(model).empty?
        return erro('Salve o arquivo antes: o LayOut usa as cenas salvas.') if model.modified?
        cenas = cenas_para_pranchas(model)
        return erro('Não achei as peças do móvel neste arquivo.') if cenas.empty?
        folhas = PranchasLayout.diagramar(cenas)
        destino = destino_layout(model)
        PranchasLayout.montar(model.path, destino, File.basename(model.path, '.*'), folhas)
        esc = folhas.map { |f| f['escala'] }.compact.uniq.map { |e| "1:#{e}" }.join(' e ')
        { 'ok' => true, 'caminho' => destino, 'msg' => "#{folhas.size} folhas A3 (#{esc}) em #{File.basename(destino)}, na pasta do móvel." }
      rescue StandardError => e
        erro("Não deu para montar as pranchas: #{e.message}")
      end

      def cmd_pranchas
        model = Sketchup.active_model
        if model.modified? && !model.path.to_s.empty?
          return unless UI.messagebox('Para montar as pranchas, o arquivo precisa estar salvo. Salvar agora?', MB_YESNO) == IDYES
          model.save
        end
        r = pranchas(model)
        unless r['ok']
          UI.messagebox(r['msg'])
          return
        end
        if UI.messagebox("#{r['msg']}\n\nAbrir no LayOut agora?", MB_YESNO) == IDYES
          UI.openURL('file:///' + r['caminho'].tr('\\', '/'))
        end
      end

      def inverter_cortes(model)
        lista = cortes(model)
        return erro('Este arquivo não tem cortes de detalhamento: crie as cenas primeiro.') if lista.empty?
        model.start_operation('planê.mob: inverter cortes', true)
        begin
          lista.each do |sp|
            a, b, c, d = sp.get_plane
            sp.set_plane([-a, -b, -c, -d])
          end
          model.commit_operation
        rescue StandardError => e
          model.abort_operation
          return erro("Não deu para inverter: #{e.message}")
        end
        Sketchup.write_default(PREF, 'cortes_invertidos', sentido > 0)
        { 'ok' => true, 'msg' => "#{lista.size} corte(s) invertido(s). Os próximos arquivos já saem deste lado." }
      end

      # ------------------------------------------------------------ arquivos que esperam as cenas

      # A lista fica num .json próprio: no Windows o read_default do SketchUp tenta executar o
      # texto guardado e quebra (SyntaxError) com caminhos como C:/Users/..., e as cenas não saíam.
      def arquivo_pendentes
        base = ENV['APPDATA'].to_s.empty? ? Sketchup.temp_dir.to_s : File.join(ENV['APPDATA'], 'planemob')
        Dir.mkdir(base) unless File.directory?(base)
        File.join(base, 'pendentes.json')
      end

      def pendentes
        arq = arquivo_pendentes
        return [] unless File.file?(arq)
        v = Util.ler_json(File.read(arq, encoding: 'UTF-8'))
        v.is_a?(Array) ? v : []
      rescue StandardError, ScriptError
        []
      end

      def salvar_pendentes(lista)
        File.write(arquivo_pendentes, Util.json(lista.uniq.last(200)), encoding: 'UTF-8')
      rescue StandardError
        nil
      end

      # chamado pelo observador quando um arquivo abre: só age nos que esta função gerou
      def ao_abrir(model)
        return if model.nil? || model.path.to_s.empty?
        caminho = normaliza(model.path)
        lista = pendentes
        if lista.include?(caminho)
          salvar_pendentes(lista - [caminho])
          UI.start_timer(0.8, false) do
            m = Sketchup.active_model
            if m && normaliza(m.path) == caminho
              r = criar_cenas(m, auto: true)
              Sketchup.status_text = "planê.mob: #{r['msg']}" if r
              atualizar_janela
            end
          end
        end
        UI.start_timer(0.3, false) { religar_janela }
      rescue StandardError, ScriptError
        nil
      end

      class ObservadorApp < Sketchup::AppObserver
        def onOpenModel(model) Detalhar.ao_abrir(model) end
        def onNewModel(_model) UI.start_timer(0.3, false) { Detalhar.religar_janela } end
        def expectsStartupModelNotifications; true; end
      end

      def observar
        return if @observando
        Sketchup.add_observer(ObservadorApp.new)
        @observando = true
      end

      # ------------------------------------------------------------ janela

      def arquivo_do_movel?(model)
        n = File.basename(model.path.to_s)
        n =~ /\A[MP]\d{2,3}(?=\D|\z)/i && n !~ /\AM00/i ? true : false
      end

      def estado(model, op = {})
        tipo = op['tipo'] == 'P' ? 'P' : (op['tipo'] == 'M' ? 'M' : nil)
        insts = alvos(model)
        tipo ||= !insts.empty? && insts.all? { |i| nome_padrao(i) =~ MARMORARIA } ? 'P' : 'M'
        salvo = !model.path.to_s.empty?
        info = { 'salvo' => salvo, 'tipo' => tipo, 'limite' => LIMITE, 'qtd' => insts.size,
                 'arquivo_atual' => salvo ? File.basename(model.path) : '', 'itens' => [],
                 'cenas' => cenas_feitas(model).size, 'cortes' => cortes(model).size }
        if salvo && (arquivo_do_movel?(model) || info['cenas'] > 0 || @analisar_aqui == normaliza(model.path))
          info['plano'] = plano_movel(model, op['automatico'] ? {} : nil)
          info['analisado'] = true
        end
        if salvo && !insts.empty? && insts.size <= LIMITE
          info['pasta'] = destino(model, tipo)
          info['marmoraria'] = tipo == 'P' && normaliza(info['pasta']) != normaliza(File.dirname(model.path))
          plano(model, insts, tipo, op['atualizar'] != false, op['nomes'].is_a?(Hash) ? op['nomes'] : {}).each do |it|
            info['itens'] << { 'id' => it[:id], 'codigo' => it[:codigo], 'nome' => it[:nome], 'atualiza' => it[:atualiza],
                               'vinculo' => it[:vinculo], 'planemob' => !Util.movel_de(it[:inst]).nil?, 'mesmo_codigo' => it[:codigo] == codigo_spec(it[:inst]) }
          end
          info['tem_vinculo'] = info['itens'].any? { |x| x['vinculo'] }
        end
        info
      rescue StandardError => e
        { 'salvo' => false, 'erro' => e.message, 'itens' => [] }
      end

      def abrir
        observar
        if @dlg && @dlg.visible?
          @dlg.bring_to_front
          atualizar_janela
          return
        end
        @dlg = UI::HtmlDialog.new(dialog_title: 'planê.mob · detalhamento', preferences_key: 'ArqLais_Marce_Detalhar', scrollable: true, resizable: false,
                                  width: 420, height: 820, style: UI::HtmlDialog::STYLE_UTILITY)
        @dlg.set_file(File.join(PASTA_UI, 'detalhar.html'))
        @dlg.add_action_callback('pronto') { |_c, j| @op = Util.ler_json(j) || {}; atualizar_janela }
        @dlg.add_action_callback('estado') { |_c, j| @op = Util.ler_json(j) || {}; atualizar_janela }
        @dlg.add_action_callback('gerar') do |_c, j|
          @op = Util.ler_json(j) || {}
          responder(gerar(Sketchup.active_model, @op))
          atualizar_janela
        end
        @dlg.add_action_callback('abrirGerado') { |_c, j| responder(abrir_gerado(Sketchup.active_model, (Util.ler_json(j) || {})['i'])) }
        @dlg.add_action_callback('cenas') do |_c, j|
          aj = (Util.ler_json(j) || {})['ajuste']
          responder(criar_cenas(Sketchup.active_model, ajuste: aj.is_a?(Hash) ? aj : nil))
          @op = (@op || {}).merge('automatico' => false)
          atualizar_janela
        end
        @dlg.add_action_callback('analisar') do |_c, _j|
          m = Sketchup.active_model
          @analisar_aqui = normaliza(m.path) unless m.path.to_s.empty?
          atualizar_janela
        end
        @dlg.add_action_callback('inverter') { |_c, _j| responder(inverter_cortes(Sketchup.active_model)) }
        @dlg.add_action_callback('pasta') { |_c, j| abrir_pasta(Sketchup.active_model, (Util.ler_json(j) || {})['tipo']) }
        @dlg.set_on_closed { soltar_observador }
        ligar_observador(Sketchup.active_model)
        @dlg.show
      end

      def responder(r)
        @dlg.execute_script("detalharFeito(#{Util.json(r)})") if @dlg && @dlg.visible?
      end

      def atualizar_janela
        return unless @dlg && @dlg.visible?
        @dlg.execute_script("detalharEstado(#{Util.json(estado(Sketchup.active_model, @op || {}))})")
      rescue StandardError
        nil
      end

      def ligar_observador(model)
        soltar_observador
        @obs ||= ObservadorSelecao.new
        model.selection.add_observer(@obs)
        @obs_model = model
      rescue StandardError
        nil
      end

      def soltar_observador
        @obs_model.selection.remove_observer(@obs) if @obs_model && @obs
      rescue StandardError
        nil
      ensure
        @obs_model = nil
      end

      # outro arquivo abriu com a janela aberta: a janela passa a olhar para ele
      def religar_janela
        return unless @dlg && @dlg.visible?
        ligar_observador(Sketchup.active_model)
        atualizar_janela
      end

      def abrir_pasta(model, tipo)
        return if model.path.to_s.empty?
        UI.openURL('file:///' + destino(model, tipo == 'P' ? 'P' : 'M').tr('\\', '/'))
      end

      # a seleção muda muito (arrastar seleciona dezenas de vezes): a janela atualiza uma vez, logo depois
      def avisar_selecao
        return unless @dlg && @dlg.visible?
        return if @aviso_marcado
        @aviso_marcado = true
        UI.start_timer(0.15, false) do
          @aviso_marcado = false
          atualizar_janela
        end
      end

      class ObservadorSelecao < Sketchup::SelectionObserver
        def onSelectionBulkChange(_s); Detalhar.avisar_selecao; end
        def onSelectionCleared(_s); Detalhar.avisar_selecao; end
        def onSelectionAdded(_s, _e); Detalhar.avisar_selecao; end
        def onSelectionRemoved(_s, _e); Detalhar.avisar_selecao; end
      end

      # ------------------------------------------------------------ menu (sem janela)

      def cmd_cenas
        model = Sketchup.active_model
        unless cenas_feitas(model).empty?
          return unless UI.messagebox('Este arquivo já tem as cenas de detalhamento da planê.mob. Refazer? As suas outras cenas ficam.', MB_YESNO) == IDYES
        end
        r = criar_cenas(model)
        UI.messagebox(r['msg'])
      end

      def cmd_cotas
        r = cotar(Sketchup.active_model)
        UI.messagebox(r['msg'])
      end

      def cmd_inverter
        r = inverter_cortes(Sketchup.active_model)
        r['ok'] ? (Sketchup.status_text = "planê.mob: #{r['msg']}") : UI.messagebox(r['msg'])
      end
    end
  end
end
