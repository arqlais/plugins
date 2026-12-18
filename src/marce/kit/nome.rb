# planê.mob · decoração — nome personalizado em letras de feltro (quarto de criança, porta, painel).
# Cada letra é um grupo próprio, com a cor dela, como as letras de feltro de verdade; a palavra
# inteira também pode sair numa peça só (bom para a letra cursiva). O conjunto guarda as opções
# no dicionário da planê.mob: selecione e atualize o texto, a fonte, as cores e as medidas.
require 'json'

module ArqLais
  module Marce
    module Kit
      module Nome
        B = Base
        G = Geom2
        MAX_LETRAS = 30
        ETIQUETA = 'planê.mob · decoração'.freeze
        # cores de feltro (a primeira de cada par é o nome que aparece no material)
        CORES = {
          'rose' => ['rosé', 'D1ADA4'], 'rose_claro' => ['rosé claro', 'E1CAC4'], 'terracota' => ['terracota', 'B5674A'],
          'mostarda' => ['mostarda', 'D4A24C'], 'salvia' => ['sálvia', '9FAE94'], 'petroleo' => ['azul-petróleo', '3E4D59'],
          'cru' => ['cru', 'F2EFE8'], 'cinza' => ['cinza', 'A7A39E']
        }.freeze
        ORDEM_CORES = %w[rose mostarda salvia terracota petroleo rose_claro cinza cru].freeze
        # fontes que vêm em todo Windows; [nome da fonte, negrito]
        FONTES = {
          'reta' => ['Segoe UI', true], 'infantil' => ['Comic Sans MS', true],
          'cursiva' => ['Segoe Script', true], 'serifa' => ['Georgia', true]
        }.freeze

        module_function

        def handle(acao, p)
          case acao
          when 'pick'
            Sketchup.active_model.select_tool(
              Pickers::FacePicker.new('Nome: clique na parede, no meio de onde o nome vai ficar') do |face, tr, pt|
                Sketchup.active_model.select_tool(nil)
                res = begin
                  fr = G.referencial(face, tr)
                  fazer(fr.merge(origem: pt), p)
                rescue StandardError => e
                  B.erro("Não foi possível: #{e.message}")
                end
                Kit.avisar('nome', res)
              end
            )
            B.ok('Clique na parede no ponto onde fica o meio do nome (pode ser dentro de um grupo). Esc cancela.', 'clicando' => true)
          when 'build'
            g = selecionado
            return atualizar(g, p) if g
            fazer(referencial_da_selecao, p)
          when 'update'
            g = selecionado
            return B.erro('Selecione um nome feito pela planê.mob para atualizar.') unless g
            atualizar(g, p)
          when 'edit'
            g = selecionado
            return B.erro('Selecione um nome feito pela planê.mob.') unless g
            B.ok('Opções do nome carregadas. Mude o que quiser e clique em atualizar.', 'valores' => opcoes_de(g))
          else
            B.erro('Ação desconhecida.')
          end
        end

        # ---- seleção ----
        def nome?(ent)
          B.instancia?(ent) && B.tipo_de(ent) == 'nome'
        end

        def selecionado(sel = B.selecao.to_a)
          sel.find { |e| nome?(e) }
        end

        def opcoes_de(g)
          JSON.parse(g.get_attribute(DICT, 'opcoes', '{}').to_s)
        rescue JSON::ParserError
          {}
        end

        # sem clique: no meio da face selecionada; sem face, em pé no ponto de origem, de frente
        def referencial_da_selecao
          f, tr = B.faces_selecionadas.first
          if f
            fr = G.referencial(f, tr)
            c = f.bounds.center.transform(tr)
            return fr.merge(origem: G.para_3d(G.para_2d(c, fr), fr))
          end
          { origem: Geom::Point3d.new(0, 0, 0), u: Geom::Vector3d.new(1, 0, 0), v: Geom::Vector3d.new(0, 0, 1), n: Geom::Vector3d.new(0, -1, 0) }
        end

        # ---- opções (números limitados, texto sem quebra de linha) ----
        def texto(p)
          p['texto'].to_s.gsub(/[\r\n\t]+/, ' ').strip.squeeze(' ')
        end

        def medidas(p)
          alt = B.num(p['alt'], 20).clamp(3, 150)
          {
            alt: B.cm(alt), esp: B.cm(B.num(p['esp'], 1).clamp(0.2, 10)),
            espaco: B.cm(B.num(p['espaco'], 2).clamp(0, 50)), afastar: B.mm(1)
          }
        end

        def fonte(p)
          if p['fonte'] == 'outra' && !p['fonte_nome'].to_s.strip.empty?
            [p['fonte_nome'].to_s.strip[0, 60], true]
          else
            FONTES[p['fonte'].to_s] || FONTES['reta']
          end
        end

        # cor de cada letra (n letras, sem contar os espaços)
        def cores(p, n)
          c1 = CORES.key?(p['cor1'].to_s) ? p['cor1'].to_s : 'rose'
          c2 = CORES.key?(p['cor2'].to_s) ? p['cor2'].to_s : 'petroleo'
          case p['cores'].to_s
          when 'alternar' then Array.new(n) { |i| i.even? ? c1 : c2 }
          when 'colorido'
            ini = ORDEM_CORES.index(c1) || 0
            Array.new(n) { |i| ORDEM_CORES[(ini + i) % ORDEM_CORES.size] }
          else Array.new(n, c1)
          end
        end

        def material(chave)
          nome, hex = CORES[chave] || CORES['rose']
          B.material("planê.mob · feltro #{nome}", hex)
        end

        # ---- desenho ----
        def fazer(fr, p)
          t = texto(p)
          return B.erro('Escreva o nome (ou a palavra) que vai na parede.') if t.empty?
          return B.erro("Nome muito comprido: até #{MAX_LETRAS} letras.") if t.length > MAX_LETRAS
          m = medidas(p)
          res = nil
          B.operacao('planê.mob · nome em letras de feltro') do
            g = B.model.active_entities.add_group
            res = montar(g, p)
            raise 'nenhuma letra saiu: troque a fonte' if res[:letras].zero?
            o = fr[:origem].offset(fr[:n], m[:afastar])
            g.transformation = Geom::Transformation.axes(o, fr[:u], fr[:v], fr[:n])
            B.selecao.clear
            B.selecao.add(g)
          end
          resultado(res, 'Nome feito. Um Ctrl+Z desfaz; para mudar, selecione e atualize.')
        end

        def atualizar(g, p)
          t = texto(p)
          return B.erro('Escreva o nome (ou a palavra) que vai na parede.') if t.empty?
          return B.erro("Nome muito comprido: até #{MAX_LETRAS} letras.") if t.length > MAX_LETRAS
          res = nil
          B.operacao('planê.mob · atualizar nome') do
            g.entities.clear!
            res = montar(g, p)
            raise 'nenhuma letra saiu: troque a fonte' if res[:letras].zero?
          end
          resultado(res, 'Nome atualizado no mesmo lugar. Um Ctrl+Z volta o anterior.')
        end

        def resultado(res, msg)
          B.ok(msg, 'stats' => [['letras', res[:letras].to_s], ['largura', "#{B.br(B.to_cm(res[:largura]), 1)} cm"],
                                ['altura', "#{B.br(B.to_cm(res[:altura]), 1)} cm"], ['peças de feltro', res[:pecas].to_s]] +
                               res[:por_cor].map { |nome, q| ["feltro #{nome}", "#{q} peça(s)"] })
        end

        # Monta as letras dentro do grupo (coordenadas do grupo: x ao longo do nome, y para cima,
        # z saindo da parede). O meio do nome fica na origem do grupo e o fundo das letras em z = 0.
        def montar(g, p)
          t = texto(p)
          m = medidas(p)
          nome_fonte, negrito = fonte(p)
          inteiro = p['pecas'].to_s == 'inteiro'
          pedacos = inteiro ? [t] : t.chars
          visiveis = pedacos.reject { |c| c =~ /\A\s+\z/ }
          cor_de = cores(p, inteiro ? 1 : visiveis.size)
          ents = g.entities
          x = 0.0
          letras = []
          k = 0
          pedacos.each do |c|
            if c =~ /\A\s+\z/
              x += m[:alt] * 0.35
              next
            end
            lg = ents.add_group
            lg.entities.add_3d_text(c, TextAlignLeft, nome_fonte, negrito, false, m[:alt], 0.0, 0.0, true, m[:esp])
            bb = lg.bounds
            if bb.empty?
              lg.erase!
              next
            end
            # encosta o fundo da letra no plano da parede e põe a letra depois da anterior
            lg.transform!(Geom::Transformation.translation(Geom::Vector3d.new(x - bb.min.x, 0, -bb.min.z)))
            lg.name = inteiro ? "nome #{c}" : "letra #{c}"
            chave = cor_de[k] || cor_de.last
            lg.material = material(chave)
            B.marcar(lg, 'nome_letra', 'cor' => chave)
            letras << lg
            k += 1
            x += bb.width + m[:espaco]
          end
          largura = 0.0
          altura = 0.0
          unless letras.empty?
            caixa = Geom::BoundingBox.new
            letras.each { |l| caixa.add(l.bounds.min, l.bounds.max) }
            largura = caixa.width
            altura = caixa.height
            centro = Geom::Vector3d.new(-(caixa.min.x + caixa.max.x) / 2.0, -(caixa.min.y + caixa.max.y) / 2.0, 0)
            letras.each { |l| l.transform!(Geom::Transformation.translation(centro)) }
          end
          g.name = "Nome · #{t}"
          g.layer = B.etiqueta(ETIQUETA)
          B.marcar(g, 'nome', 'opcoes' => JSON.generate(p.merge('texto' => t)))
          por_cor = Hash.new(0)
          letras.each { |l| por_cor[CORES[l.get_attribute(DICT, 'cor').to_s][0]] += 1 }
          { letras: inteiro ? t.delete(' ').length : letras.size, pecas: letras.size, largura: largura, altura: altura, por_cor: por_cor.to_a }
        end
      end
    end
  end
end
