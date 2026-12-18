# Teste do lado Ruby da planê.mob com a API simulada (test/sketchup_stub.rb).
# Gera as peças com o motor JS real (node) e constrói no "modelo" simulado.
# Uso: ruby test/ruby_test.rb
require_relative 'sketchup_stub'
require 'minitest/autorun'
require 'tmpdir'

RAIZ = File.expand_path('..', __dir__)

module ArqLais
  module Marce
    VERSAO = 'teste'.freeze
    PASTA = File.join(RAIZ, 'src', 'marce')
    PASTA_UI = File.join(PASTA, 'ui')
    DICT = 'marce'.freeze
  end
end
%w[util materiais volume biblioteca construtor abrir_fechar exportar autoteste rodape recorte ferramentas].each { |f| require File.join(RAIZ, 'src', 'marce', f) }

def dados_do_motor(cenario)
  js = <<~JS
    const E = require(#{File.join(RAIZ, 'src/marce/ui/engine.js').inspect});
    let s = E.specPadrao('balcao');
    s.L = 3087; s.D = 580; s.H = 776; s.base.tipo = 'suspenso';
    s.cuba.ativa = true; s.cuba.centro = 900;
    s.colunas = E.autoColunas(s);
    s.colunas[0].secoes = [E.novaSecao('temperos')]; s.colunas[0].largura = 250;
    s.colunas[3].secoes = [E.novaSecao('gavetas', { itens: [{ tipo: 'interna' }, { tipo: 'gaveta' }, { tipo: 'gaveta' }] })];
    s.colunas[5].secoes = [E.novaSecao('lixeira')];
    if (#{cenario.inspect} === 'arco') { s = E.specPadrao('personalizado'); s.composicao = 'espelho_arco'; s.colunas = E.autoColunas(s); }
    const m = E.calcular(s);
    process.stdout.write(JSON.stringify({ spec: s, relatorio: false, modelo: { pecas: m.pecas, conjuntos: m.conjuntos, dims: m.dims, resumo: m.resumo }, lista: E.listaDePecas(m.pecas, s.materiais) }));
  JS
  JSON.parse(IO.popen(['node', '-e', js], &:read))
end

class TesteMarce < Minitest::Test
  def teardown
    aninhadas = Sketchup.active_model.ops.select { |o| o[0] == :aninhada }
    assert_empty aninhadas, 'operação aberta dentro de outra'
  end

  M = ArqLais::Marce

  def setup
    Sketchup.reset!
    @model = Sketchup.active_model
  end

  def volume_girado
    d = @model.definitions.add('Volume')
    pts = [[0, 0, 0], [3087, 0, 0], [3087, 580, 0], [0, 580, 0]].map { |q| Geom::Point3d.new(q[0].mm, q[1].mm, q[2].mm) }
    d.entities.add_face(pts).pushpull(776.mm)
    # girado 90° e deslocado; a câmera está em -y, então a frente deve ser o lado voltado para -y do mundo
    t = Geom::Transformation.translation([1000.mm, 2000.mm, 100.mm]) * Geom::Transformation.rotation(Geom::Point3d.new(0, 0, 0), Geom::Vector3d.new(0, 0, 1), 180.degrees)
    inst = @model.entities.add_instance(d, t)
    @model.selection << inst
    inst
  end

  def test_leitura_do_volume
    volume_girado
    v = M::Volume.ler(@model)
    refute_nil v
    assert_in_delta 3087, v[:L], 0.5
    assert_in_delta 580, v[:D], 0.5
    assert_in_delta 776, v[:H], 0.5
    assert_in_delta 100, v[:elevacao], 0.5
    # eixo y aponta para o fundo (para longe da câmera, que está em -y)
    assert_operator v[:yaxis].y, :>, 0.9
    # destro: x * y = z para cima
    assert_operator (v[:xaxis] * v[:yaxis]).z, :>, 0.9
    assert_equal 'balcao', M::Volume.tipo_sugerido(v)
  end

  def test_gera_movel_completo
    inst = volume_girado
    v = M::Volume.ler(@model)
    dados = dados_do_motor('balcao')
    grupo, erros = M::Construtor.gerar(@model, dados, { ancora: v, volume: inst })
    assert_equal 0, erros
    assert inst.hidden?, 'o volume deve ficar escondido'
    assert_equal 'planê.mob · volumes', inst.layer.name
    # todas as peças criadas (diretamente ou dentro de conjuntos)
    total = 0
    conj = 0
    contar = lambda do |ents|
      ents.each do |e|
        if e.is_a?(Sketchup::Group)
          conj += 1
          contar.call(e.entities)
        else
          total += 1
        end
      end
    end
    contar.call(grupo.entities)
    assert_equal dados['modelo']['pecas'].length, total
    assert_equal dados['modelo']['conjuntos'].length, conj
    # gaveta interna: presa no móvel (mesmo nível do gavetão) e dependente dele
    interna = grupo.entities.find { |e| e.is_a?(Sketchup::Group) && e.name.start_with?('Gaveta interna') }
    refute_nil interna
    gavetao = grupo.entities.find { |e| e.is_a?(Sketchup::Group) && e.get_attribute('marce', 'mov_id') == interna.get_attribute('marce', 'mov_requer') }
    refute_nil gavetao, 'interna aponta para o gavetão'
    M::AbrirFechar.alternar(interna)
    assert M::AbrirFechar.aberto?(gavetao), 'abrir a interna abre o gavetão junto'
    assert M::AbrirFechar.aberto?(interna)
    M::AbrirFechar.alternar(gavetao)
    refute M::AbrirFechar.aberto?(interna), 'fechar o gavetão fecha a interna'
    refute M::AbrirFechar.aberto?(gavetao)
    # atributos para editar depois
    spec = JSON.parse(grupo.get_attribute('marce', 'spec'))
    assert_equal 3087, spec['L']
    assert_equal [:start, 'planê.mob: gerar móvel'], @model.ops.first
    assert_equal [:commit], @model.ops.last
    # materiais com textura de veio
    mat = @model.materials['planê.mob · Duratex Carvalho Hanover'] # textura real do catálogo
    refute_nil mat
    refute_nil mat.texture
    # definições reaproveitadas (portas iguais compartilham a mesma)
    assert_operator @model.definitions.length, :<, total
  end

  def test_abrir_fechar
    inst = volume_girado
    v = M::Volume.ler(@model)
    grupo, = M::Construtor.gerar(@model, dados_do_motor('balcao'), { ancora: v, volume: inst })
    porta = grupo.entities.find { |e| e.is_a?(Sketchup::Group) && e.get_attribute('marce', 'mov_tipo') == 'giro' }
    refute_nil porta
    refute M::AbrirFechar.aberto?(porta)
    M::AbrirFechar.alternar(porta)
    assert M::AbrirFechar.aberto?(porta), 'abre'
    M::AbrirFechar.alternar(porta)
    refute M::AbrirFechar.aberto?(porta), 'fecha de volta exatamente na posição original'
    porta.transformation.to_a.zip(Geom::Transformation.new.to_a).each { |a, b| assert_in_delta b, a, 1e-9 }
    # nada é gravado durante a animação (Ctrl+Z não fica com passos soltos)
    assert_nil porta.get_attribute('marce', 'aberto')
    M::AbrirFechar.todos(grupo, true)
    gav = grupo.entities.find { |e| e.is_a?(Sketchup::Group) && e.get_attribute('marce', 'mov_tipo') == 'corre' }
    assert_operator gav.transformation.m[1][3], :<, 0, 'gaveta deve correr para a frente (-y)'
    M::AbrirFechar.todos(grupo, false)
    refute M::AbrirFechar.aberto?(gav)
  end

  def test_contorno_da_ferramenta_no_lugar_certo
    inst = volume_girado
    v = M::Volume.ler(@model)
    grupo, = M::Construtor.gerar(@model, dados_do_motor('balcao'), { ancora: v, volume: inst })
    porta = grupo.entities.find { |e| e.is_a?(Sketchup::Group) && e.get_attribute('marce', 'mov_tipo') == 'giro' }
    def porta.bounds
      bb = Geom::BoundingBox.new
      entities.each { |e| bb.add(e.bounds) }
      bb
    end
    f = M::AbrirFechar::Ferramenta.new
    f.activate
    f.instance_variable_set(:@alvo, porta)
    f.instance_variable_set(:@tr, grupo.transformation)
    ext = f.getExtents
    refute ext.empty?, 'informa a área do desenho (não some no zoom)'
    # o contorno fica sobre o móvel no mundo (perto do volume), não na origem
    assert_operator ext.min.x.to_mm, :<, 1000 + 1
    assert_operator ext.max.x.to_mm, :>, -2087 - 1
    assert_operator ext.min.y.to_mm, :>, 1420 - 700
  end

  def test_volume_dentro_de_grupo_em_edicao
    inst = volume_girado
    # simula: o volume está dentro de um grupo aberto, deslocado 5 m em x
    grupo_aberto = Struct.new(:transformation).new(Geom::Transformation.translation([5000.mm, 0, 0]))
    @model.active_path = [grupo_aberto]
    v = M::Volume.ler(@model)
    assert_nil @model.active_path, 'fecha a edição do grupo antes de gerar'
    assert_in_delta(-2087 + 5000, v[:origem].x.to_mm, 0.5)
    assert_in_delta 3087, v[:L], 0.5
    refute inst.nil?
  end

  def test_botao_direito_nao_mexe_no_modelo
    volume_girado
    @model.active_path = [Object.new]
    assert M::Volume.provavel?(@model)
    refute_nil @model.active_path, 'só confere, sem fechar a edição'
  end

  def test_animacao_com_erro_nao_trava
    inst = volume_girado
    v = M::Volume.ler(@model)
    grupo, = M::Construtor.gerar(@model, dados_do_motor('balcao'), { ancora: v, volume: inst })
    porta = grupo.entities.find { |e| e.is_a?(Sketchup::Group) && e.get_attribute('marce', 'mov_tipo') == 'giro' }
    def porta.move!(_t); raise 'modelo fechado'; end
    M::AbrirFechar.alternar(porta)
    assert_empty M::AbrirFechar.instance_variable_get(:@animando), 'libera a porta mesmo com erro'
  end

  def test_falha_antes_de_comecar_nao_desfaz_outra_operacao
    assert_raises(RuntimeError) { M::Construtor.gerar(@model, { 'spec' => {}, 'modelo' => { 'pecas' => [] } }, {}) }
    refute @model.ops.include?([:abort]), 'não chama abort sem start'
  end

  def test_lista_do_projeto_com_atributo_corrompido
    g = @model.entities.add_group
    g.set_attribute('marce', 'spec', '{}')
    g.set_attribute('marce', 'lista', '{"quebrado": 1}')
    salvo = nil
    M::Exportar.singleton_class.send(:define_method, :salvar_csv) { |csv, _n| salvo = csv; '/tmp/x.csv' }
    M::Exportar.lista_do_projeto(@model)
    refute_nil salvo, 'exporta mesmo com um móvel corrompido'
  end

  def test_editar_nao_deixa_componentes_velhos
    inst = volume_girado
    v = M::Volume.ler(@model)
    grupo, = M::Construtor.gerar(@model, dados_do_motor('balcao'), { ancora: v, volume: inst })
    n1 = @model.definitions.length
    3.times { M::Construtor.gerar(@model, dados_do_motor('balcao'), { grupo: grupo }) }
    assert_equal n1, @model.definitions.length, 'regenerar 3x não acumula definições'
  end

  def test_edicao_regenera_no_mesmo_grupo
    inst = volume_girado
    v = M::Volume.ler(@model)
    grupo, = M::Construtor.gerar(@model, dados_do_motor('balcao'), { ancora: v, volume: inst })
    t0 = grupo.transformation.to_a
    grupo2, = M::Construtor.gerar(@model, dados_do_motor('arco'), { grupo: grupo })
    assert_same grupo, grupo2
    assert_equal t0, grupo2.transformation.to_a
    assert_equal 'Móvel personalizado', grupo2.name
  end

  def test_detecta_cuba
    inst = volume_girado
    v = M::Volume.ler(@model)
    t = M::Volume.transformacao(v)
    cd = @model.definitions.add('Cuba inox 50x40')
    cd.entities.add_face([[0, 0, 0], [500, 0, 0], [500, 400, 0], [0, 400, 0]].map { |q| Geom::Point3d.new(q[0].mm, q[1].mm, 0) }).pushpull(200.mm)
    # cuba alinhada ao móvel: canto em x = 650, y = 100 (local) -> centro em 900 mm
    @model.entities.add_instance(cd, t * Geom::Transformation.translation([650.mm, 100.mm, 600.mm]))
    cuba = M::Volume.detectar_cuba(@model, t, v[:L], v[:D], v[:H])
    refute_nil cuba, 'a cuba deveria ser encontrada'
    assert_equal 900, cuba['centro']
    assert_equal 500, cuba['largura']
    assert_equal 400, cuba['profundidade']
    refute inst.nil?
  end
end

class TesteAutoteste < Minitest::Test
  M = ArqLais::Marce
  def setup
    Sketchup.reset!
    @model = Sketchup.active_model
  end

  def test_autoteste_confere_um_movel_e_desfaz
    dados = dados_do_motor('video').merge('nome' => 'cozinha')
    r = M::Autoteste.rodar_caso(dados)
    falhas = r['itens'].reject { |i| i['ok'] }
    assert_empty falhas.map { |i| "#{i['nome']}: #{i['detalhe']}" }, 'autoteste aponta falha num móvel correto'
    assert_equal [:abort], @model.ops.last, 'autoteste desfaz tudo no fim'
    refute @model.ops.include?([:commit]), 'nada fica gravado no modelo'
    assert_empty @model.ops.select { |o| o[0] == :aninhada }, 'nenhuma operação aberta dentro de outra'
  end

  def test_autoteste_ambiente
    amb = M::Autoteste.ambiente
    assert amb['itens'].find { |i| i['nome'] == 'arquivos da janela' }['ok'], 'arquivos da janela presentes'
  end
end

class TestePranchaViva < Minitest::Test
  M = ArqLais::Marce
  def setup
    Sketchup.reset!
    @model = Sketchup.active_model
  end

  def test_relatorio_ligado_ao_movel_e_atualizado
    dados = dados_do_motor('video')
    grupo, = M::Construtor.gerar(@model, dados, {})
    html = "<!doctype html><html><head></head><body>x</body></html>"
    caminho = M::Exportar.salvar_relatorio(@model, html, 'Relatorio - Teste Laís', { 'spec' => dados['spec'] }, grupo, abrir: false)
    arq = caminho.sub(/\.html\z/, '.dados.js')
    assert File.exist?(arq), 'grava o arquivo de dados ao lado'
    assert_includes File.read(caminho, encoding: 'UTF-8'), 'MarceRelatorio.vigiar(', 'prancha passa a acompanhar o arquivo'
    assert_equal caminho, grupo.get_attribute('marce', 'relatorio'), 'móvel lembra da prancha'
    selo1 = File.read(arq, encoding: 'UTF-8')[/"selo":"(\d+)"/, 1]
    sleep 0.01
    assert M::Exportar.atualizar_prancha(@model, grupo, capturar: false), 'atualiza a prancha'
    selo2 = File.read(arq, encoding: 'UTF-8')[/"selo":"(\d+)"/, 1]
    refute_equal selo1, selo2, 'dados novos com selo novo'
    assert_includes File.read(arq, encoding: 'UTF-8'), 'MarceRelatorio.receberDados('
    assert_empty @model.ops.select { |o| o[0] == :aninhada }
  ensure
    [caminho, arq].compact.each { |f| File.delete(f) if File.exist?(f) }
  end

  def test_sem_relatorio_nao_atualiza
    grupo, = M::Construtor.gerar(@model, dados_do_motor('video'), {})
    assert_nil M::Exportar.atualizar_prancha(@model, grupo, capturar: false)
  end
end

class TesteCorredica < Minitest::Test
  M = ArqLais::Marce
  def setup
    Sketchup.reset!
    @model = Sketchup.active_model
  end

  def test_intermediario_anda_a_metade_com_a_gaveta
    grupo, = M::Construtor.gerar(@model, dados_do_motor('video'), {})
    gav = grupo.entities.find { |e| e.is_a?(Sketchup::Group) && e.name.start_with?('Gaveta ') }
    refute_nil gav
    meio = gav.entities.find { |e| e.is_a?(Sketchup::Group) && e.get_attribute('marce', 'mov_segue') }
    refute_nil meio, 'perfil intermediário fica dentro da gaveta, como seguidor'
    M::AbrirFechar.alternar(gav)
    dg = gav.transformation.to_a[13]
    dm = meio.transformation.to_a[13]
    assert_operator dg, :<, 0, 'gaveta abre para a frente'
    assert_in_delta(-dg / 2.0, dm, 0.02 * dg.abs, 'intermediário volta a metade (anda metade do curso no total)')
    M::AbrirFechar.alternar(gav)
    assert_in_delta 0, meio.transformation.to_a[13], 1e-9, 'fecha junto'
  end
end

# encaixe das ferragens da biblioteca (.skp) na caixa calculada pelo motor
class TesteBiblioteca < Minitest::Test
  include ArqLais::Marce
  def caixa_mm(bounds, tr)
    bb = Geom::BoundingBox.new
    8.times { |i| bb.add(tr.aplicar(bounds.corner(i))) }
    [[bb.min.x, bb.max.x], [bb.min.y, bb.max.y], [bb.min.z, bb.max.z]].map { |a, b| [a.to_mm.round(1), b.to_mm.round(1)] }
  end
  def det(tr)
    m = tr.m
    m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1]) - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0]) + m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0])
  end
  def bounds(min, tam)
    bb = Geom::BoundingBox.new
    bb.add(Geom::Point3d.new(*min.map(&:mm)), Geom::Point3d.new(*min.zip(tam).map { |a, b| (a + b).mm }))
    bb
  end

  def test_corredica_esticada_no_comprimento
    # modelo do fabricante deitado no eixo x (350 de comprimento), fora da origem
    b = bounds([5, -3, 2], [350, 12.7, 45])
    [false, true].each do |virar|
      tr = Biblioteca.encaixe(b, [12.5, 400, 45], 'encaixe' => 'esticar', 'longo' => 'y', 'virar' => virar)
      cx = caixa_mm(b, tr)
      assert_equal [0.0, 400.0], cx[1], 'comprimento esticado para 400 no eixo y'
      assert_equal [0.0, 45.0], cx[2]
      assert_in_delta 12.7, cx[0][1] - cx[0][0], 0.05, 'espessura real'
      assert_in_delta 6.25, (cx[0][0] + cx[0][1]) / 2, 0.05, 'centralizada na folga'
      assert det(tr) > 0, 'nunca espelha o componente'
    end
  end

  def test_puxador_tamanho_real_centralizado
    b = bounds([0, 0, 0], [28, 160, 12])
    tr = Biblioteca.encaixe(b, [300, 28, 12], 'encaixe' => 'real', 'longo' => 'x')
    cx = caixa_mm(b, tr)
    assert_equal [70.0, 230.0], cx[0], 'comprimento real (160) no meio dos 300'
    assert det(tr) > 0
  end

  def test_kit_apoiado_na_base
    b = bounds([0, 0, 0], [180, 450, 600])
    tr = Biblioteca.encaixe(b, [200, 470, 700], 'encaixe' => 'real', 'apoiar' => 'z')
    cx = caixa_mm(b, tr)
    assert_equal 0.0, cx[2][0], 'apoiado embaixo'
    assert_in_delta 600, cx[2][1], 0.05
    assert_in_delta 10, cx[0][0], 0.05
  end
end

# a corrediça do fabricante funciona: cada perfil vai para o seu lugar
class TesteFerragemFunciona < Minitest::Test
  include ArqLais::Marce
  def trilho(nome, x0, x1)
    d = Sketchup.active_model.definitions.add(nome)
    d.entities.bb.add(Geom::Point3d.new(x0.mm, 0, 0), Geom::Point3d.new(x1.mm, 350.mm, 45.mm))
    d
  end
  def montar
    defi = Sketchup.active_model.definitions.add('corrediça do fabricante')
    [['fixo', 0, 6.4], ['meio', 1.6, 9], ['interno', 3.6, 12.7]].shuffle.each do |n, a, b|
      t = trilho(n, a, b)
      defi.entities.add_instance(t, Geom::Transformation.new)
      defi.entities.bb.add(t.bounds)
    end
    defi
  end
  def nomes(ents); ents.itens.select { |e| e.is_a?(Sketchup::ComponentInstance) }.map { |e| e.definition.name }; end

  def test_lado_esquerdo_e_direito
    [['min', %w[fixo meio interno]], ['max', %w[interno meio fixo]]].each do |parede, (raizN, meioN, movelN)|
      raiz = Sketchup.active_model.entities.add_group.entities
      g_movel = Sketchup.active_model.entities.add_group
      g_meio = Sketchup.active_model.entities.add_group
      mv = { 'tipo' => 'trilho', 'eixo' => 'x', 'parede' => parede, 'movel' => 'C1', 'meio' => 'C2', 'id' => 'b1' }
      Biblioteca.colocar_partes(montar, Geom::Transformation.new, mv, raiz, { 'C1' => g_movel, 'C2' => g_meio }, raiz)
      assert_equal [raizN], nomes(raiz), "#{parede}: perfil junto da lateral fica no móvel"
      assert_equal [meioN], nomes(g_meio.entities), "#{parede}: intermediário anda a metade"
      assert_equal [movelN], nomes(g_movel.entities), "#{parede}: perfil interno sai com a gaveta"
    end
  end

  def test_boneco_de_escala_fica_de_fora
    defi = montar
    helen = Sketchup.active_model.definitions.add('Helen')
    helen.entities.bb.add(Geom::Point3d.new(0, 0, 0), Geom::Point3d.new(400.mm, 300.mm, 1700.mm))
    defi.entities.add_instance(helen, Geom::Transformation.new)
    assert_equal 3, Biblioteca.partes_de(defi).count { |e| Biblioteca.parte_util?(e) }
  end
end

# encaixe da dobradiça do fabricante pelo caneco (qualquer posição do bloco)
class TesteDobradicaBloco < Minitest::Test
  include ArqLais::Marce
  def test_contorno_do_recorte_de_cuba
    rc = ArqLais::Marce::Recorte
    pts = rc.retangulo(0, 0, 470.mm, 370.mm, 25.mm)
    xs = pts.map { |p| p.x.to_mm }
    ys = pts.map { |p| p.y.to_mm }
    assert_in_delta 470, xs.max - xs.min, 0.5
    assert_in_delta 370, ys.max - ys.min, 0.5
    assert_equal 28, pts.length
    assert_equal 4, rc.retangulo(0, 0, 400.mm, 300.mm, 0).length
    assert_equal 24, rc.circulo(0, 0, 17.5.mm).length
  end

  def test_classificacao_do_bloco_para_furo
    rc = ArqLais::Marce::Recorte
    assert_equal :torneira, rc.classificar('Torneira Deca 1167 gourmet', 220, 60)
    assert_equal :torneira, rc.classificar('Misturador monocomando', 300, 200)
    assert_equal :cuba, rc.classificar('Cuba inox 50x40', 500, 400)
    assert_equal :cooktop, rc.classificar('Cooktop indução 4 bocas', 600, 520)
    assert_equal :valvula, rc.classificar('Válvula 1 1/2', 60, 60)
    assert_equal :torneira, rc.classificar('Componente#12', 55, 110), 'sem nome: pequeno = torneira'
    assert_equal :cuba, rc.classificar('Componente#13', 560, 420), 'sem nome: grande = cuba'
  end

  def test_perfis_do_rodape
    r = ArqLais::Marce::Rodape
    r::PERFIS.each_key do |k|
      pts = r.perfil(k, 100, 15)
      assert pts.length >= 4, k
      assert pts.all? { |u, v| u >= -0.01 && u <= 15.01 && v >= -0.01 && v <= 100.01 }, "perfil #{k} dentro da caixa 15 × 100"
    end
  end

  def test_rodape_fecha_cantos_em_meia_esquadria
    r = ArqLais::Marce::Rodape
    prf = r.anti_horario(r.perfil('reto', 100, 15))
    # sala 1000 × 1000, arestas em qualquer sentido, lado de dentro apontando para o meio
    t = [
      { a: [0, 0, 0], b: [1000, 0, 0], n: [0, 1], o: 0 },
      { a: [1000, 1000, 0], b: [1000, 0, 0], n: [-1, 0], o: 0 },
      { a: [1000, 1000, 0], b: [0, 1000, 0], n: [0, -1], o: 0 },
      { a: [0, 0, 0], b: [0, 1000, 0], n: [1, 0], o: 0 }
    ]
    pt = r.contornos(t, prf)
    fundo = pt[0]
    assert fundo[0].any? { |q| (q[0] - 15).abs < 1e-6 && (q[1] - 15).abs < 1e-6 }, 'canto de dentro no encontro das duas faces'
    assert fundo[1].any? { |q| (q[0] - 985).abs < 1e-6 && (q[1] - 15).abs < 1e-6 }
    assert fundo[0].any? { |q| q[0].abs < 1e-6 && q[1].abs < 1e-6 }, 'encostado na parede, sem entrar nela'
    # todos os pontos do lado de dentro da sala (nada dentro da parede)
    assert pt.flatten(1).flatten(1).all? { |q| q[0] >= -1e-6 && q[0] <= 1000 + 1e-6 && q[1] >= -1e-6 && q[1] <= 1000 + 1e-6 }
    # pilar 200 × 200 no meio: rodapé por fora dele (canto de fora cresce)
    pil = [
      { a: [400, 400, 0], b: [600, 400, 0], n: [0, -1], o: 0 },
      { a: [600, 400, 0], b: [600, 600, 0], n: [1, 0], o: 0 }
    ]
    pp = r.contornos(pil, prf)
    assert pp[0][1].any? { |q| (q[0] - 615).abs < 1e-6 && (q[1] - 385).abs < 1e-6 }, 'quina do pilar em meia-esquadria'
    assert pp[0][0].any? { |q| (q[0] - 400).abs < 1e-6 && (q[1] - 385).abs < 1e-6 }, 'ponta solta corta reta'
    # recuo: piso por baixo da parede, puxa a peça para a face de dentro
    rc = r.contornos([{ a: [0, 0, 0], b: [1000, 0, 0], n: [0, 1], o: 150 }], prf)
    assert rc[0][0].map { |q| q[1] }.minmax.map(&:round) == [150, 165]
  end

  def test_rodape_acrescentar_trecho_sem_duplicar
    r = ArqLais::Marce::Rodape
    velho = [{ a: [0, 0, 0], b: [1000, 0, 0], n: [0, 1], o: 0 }, { a: [1000, 0, 0], b: [1000, 800, 0], n: [-1, 0], o: 0 }]
    novo = [{ a: [1000, 0, 0], b: [0, 0, 0], n: [0, 1], o: 0 }, { a: [1000, 800, 0], b: [0, 800, 0], n: [0, -1], o: 0 }]
    j = r.juntar_trechos(velho, novo)
    assert_equal 3, j.length, 'a mesma aresta (em qualquer sentido) entra uma vez só'
    assert_equal({ a: [1, 2, 3], b: [4, 5, 6], n: [0, 1], o: 12.0 }, r.simbolos('a' => [1, 2, 3], 'b' => [4, 5, 6], 'n' => [0, 1], 'o' => 12))
  end

  def test_rodape_trechos_ligados_olham_para_o_mesmo_lado
    r = ArqLais::Marce::Rodape
    # L de sala: o segundo trecho veio com o lado trocado e menos certeza; segue o primeiro
    t = [{ a: [0, 0, 0], b: [1000, 0, 0], n: [0, 1], o: 0, conf: 3 }, { a: [1000, 0, 0], b: [1000, 800, 0], n: [1, 0], o: 0, conf: 1 }]
    r.alinhar_lados(t)
    assert_equal [-1, 0], t[1][:n].map(&:round)
    # quina de pilar (canto de fora) já coerente: não mexe
    q = [{ a: [400, 400, 0], b: [600, 400, 0], n: [0, -1], o: 0, conf: 3 }, { a: [600, 400, 0], b: [600, 600, 0], n: [1, 0], o: 0, conf: 3 }]
    r.alinhar_lados(q)
    assert_equal [1, 0], q[1][:n].map(&:round)
    # em linha reta: mesmo lado
    l = [{ a: [0, 0, 0], b: [500, 0, 0], n: [0, 1], o: 0, conf: 2 }, { a: [500, 0, 0], b: [900, 0, 0], n: [0, -1], o: 0, conf: 0 }]
    r.alinhar_lados(l)
    assert_equal [0, 1], l[1][:n].map(&:round)
  end

  def test_muxarabi_furado_fura_a_chapa
    ents = Sketchup::Entities.new
    p = { 'nome' => 'Porta', 'dx' => 400, 'dy' => 18, 'dz' => 600, 'furos' => { 'formato' => 'quadrado', 'tam' => 20, 'passo' => 30, 'x0' => 70, 'z0' => 70, 'nx' => 3, 'nz' => 4 } }
    ArqLais::Marce::Construtor.furar_grade(ents, p)
    assert_equal 12, ents.extrusoes.length
    assert ents.extrusoes.all? { |e| e[1].y > 0.99 && (e[2] - 18.mm).abs < 1e-6 }, 'cada furo atravessa a chapa'
    p['furos']['nx'] = 100
    p['furos']['nz'] = 100
    ents2 = Sketchup::Entities.new
    ArqLais::Marce::Construtor.furar_grade(ents2, p)
    assert_equal 0, ents2.extrusoes.length, 'furos demais: chapa lisa'
  end

  def test_caneco_vai_para_o_furo_e_braco_para_a_lateral
    # bloco desenhado "deitado": caneco em (10, 20, 5) olhando para +z, braço indo para +y
    an = { centro: Geom::Point3d.new(10.mm, 20.mm, 5.mm), normal: Geom::Vector3d.new(0, 0, 1), braco: Geom::Vector3d.new(0, 1, 0) }
    alvo = Geom::Point3d.new(100.mm, 0, 900.mm)
    [-1, 1].each do |sinal|
      tr = Biblioteca.encaixe_dobradica(an, alvo, sinal)
      c = tr.aplicar(an[:centro])
      assert_in_delta 100, c.x.to_mm, 0.01
      assert_in_delta 0, c.y.to_mm, 0.01
      assert_in_delta 900, c.z.to_mm, 0.01
      # ponto 10 mm na direção do caneco (normal) vai para dentro do móvel (+y)
      q = tr.aplicar(Geom::Point3d.new(10.mm, 20.mm, 15.mm))
      assert_in_delta 10, q.y.to_mm, 0.01
      # ponto no braço vai para o lado da dobradiça
      w = tr.aplicar(Geom::Point3d.new(10.mm, 50.mm, 5.mm))
      assert_in_delta 100 + sinal * 30, w.x.to_mm, 0.01
    end
  end
end

# Ferramentas (kit/): a matemática pura. A geometria no modelo é testada em test/ferramentas_sim.rb,
# num SketchUp simulado mais completo (roda aqui como um processo à parte).
class TesteFerramentas < Minitest::Test
  K = ArqLais::Marce::Kit
  G = K::Geom2
  B = K::Base

  def cm(v) B.cm(v) end

  def setup
    Sketchup.reset!
  end

  def test_geom2_area_deslocar_recortar
    q = [[0, 0], [10, 0], [10, 10], [0, 10]]
    assert_in_delta 100, G.area(q)
    assert_in_delta 64, G.area(G.deslocar(q, 1, true)), 1e-6
    aberto = G.deslocar([[0, 0], [10, 0], [10, 10]], 1, false)
    assert_equal [[0.0, 1.0], [9.0, 1.0], [9.0, 10.0]], aberto.map { |p| p.map { |v| v.round(6) } }
    sala_l = G.anti_horario([[0, 0], [10, 0], [10, 4], [4, 4], [4, 10], [0, 10]])
    assert_in_delta 5, G.area(G.recortar(sala_l, [[3, 3], [6, 3], [6, 6], [3, 6]])), 1e-6
  end

  def test_revestimento_contas
    sala = [[0, 0], [cm(300), 0], [cm(300), cm(200)], [0, cm(200)]]
    r = K::Revestimento.paginar(sala, [], 'pc' => 60, 'pl' => 60, 'rej' => 0)
    assert_equal 15, r[:inteiras]
    assert_equal 5, r[:cortadas]
    r2 = K::Revestimento.paginar(sala, [], 'pc' => 60, 'pl' => 30, 'rej' => 2, 'padrao' => 'tijolo', 'ang' => 45)
    assert r2[:pecas].size > 30
    assert r2[:pecas].sum { |p| G.area(p[:poly]) } < G.area(sala)
    est = Hash[K::Revestimento.resumo(r, 'pc' => 60, 'pl' => 60, 'perda' => 10, 'caixa' => 1.44, 'rej' => 2)]
    assert_equal '6,00 m²', est['área revestida']
    assert_equal '6,60 m²', est['comprar (+10%)']
    assert_equal '5 cx de 1,44 m²', est['caixas']
  end

  # todos os padrões cobrem o ambiente inteiro, sem sobrar nem sobrepor (junta zero), com e sem pilar
  def test_revestimento_padroes_cobrem_a_sala
    sala = G.anti_horario([[0, 0], [410, 0], [410, 150], [250, 150], [250, 290], [0, 290]].map { |x, y| [cm(x), cm(y)] })
    K::Revestimento::PADROES.each do |pad|
      [0, 30].each do |ang|
        %w[canto centro].each do |ini|
          r = K::Revestimento.paginar(sala, [], 'padrao' => pad, 'pc' => 60, 'pl' => 20, 'seca' => true, 'ang' => ang, 'inicio' => ini)
          soma = r[:pecas].sum { |p| G.area(p[:poly]) }
          assert_in_delta G.area(sala), soma, G.area(sala) * 0.002, "#{pad} #{ang}° #{ini}"
        end
      end
      r = K::Revestimento.paginar(sala, [], 'padrao' => pad, 'pc' => 60, 'pl' => 20, 'rej' => 3)
      assert r[:pecas].sum { |p| G.area(p[:poly]) } < G.area(sala) * 0.995, "#{pad}: a junta não abriu espaço"
    end
    [[[180, 130], [210, 130], [210, 160], [180, 160]], [[100, 50], [160, 50], [160, 70], [120, 70], [120, 110], [100, 110]]].each do |furo|
      hl = furo.map { |x, y| [cm(x), cm(y)] }
      K::Revestimento::PADROES.each do |pad|
        r = K::Revestimento.paginar(sala, [hl], 'padrao' => pad, 'pc' => 60, 'pl' => 20, 'seca' => true, 'ang' => 15)
        alvo = G.area(sala) - G.area(hl)
        assert_in_delta alvo, r[:pecas].sum { |p| G.area(p[:poly]) }, alvo * 0.002, "#{pad} com pilar"
      end
    end
    a = K::Revestimento.paginar(sala, [], 'pc' => 60, 'pl' => 60, 'seca' => true, 'inicio' => 'ponto')
    c = K::Revestimento.paginar(sala, [], { 'pc' => 60, 'pl' => 60, 'seca' => true, 'inicio' => 'ponto' }, [cm(10), cm(10)])
    refute_equal a[:cortadas], c[:cortadas], 'o ponto inicial devia deslocar a grade'
  end

  def test_revestimento_limite_de_pecas
    sala = [[0, 0], [cm(5000), 0], [cm(5000), cm(5000)], [0, cm(5000)]]
    assert_raises(RuntimeError) { K::Revestimento.paginar(sala, [], 'pc' => 2, 'pl' => 2) }
  end

  # o sorteio da prévia (ferramentas.html) é o mesmo do Ruby: as peças saem iguais
  def test_sorteio_igual_ao_da_janela
    html = File.read(File.join(RAIZ, 'src', 'marce', 'ui', 'ferramentas.html'), encoding: 'UTF-8')
    fn = html[/function tileRnd\(a, b, s\) \{.*?\n  \}/m]
    refute_nil fn, 'tileRnd não achado em ferramentas.html'
    casos = [[0, 0, 9], [3, -2, 10], [-7, 5, 1], [120, -40, 2], [65_000, 3, 7]]
    js = fn + "\nprocess.stdout.write(JSON.stringify(#{casos.to_json}.map(function (c) { return tileRnd(c[0], c[1], c[2]); })));"
    vals = JSON.parse(IO.popen(['node', '-e', js], &:read))
    casos.each_with_index { |(a, b, s), i| assert_in_delta K::Revestimento.rnd(a, b, s), vals[i], 1e-12, casos[i].inspect }
  end

  def test_ripado_posicoes_e_barras
    parede = [[0, 0], [cm(300), 0], [cm(300), cm(260)], [0, cm(260)]]
    r = K::Ripado.posicoes([parede], cm(4), cm(2), 0, true, 'centro')
    assert_equal 50, r.size # (300 - 4) / 6 + 1
    assert_in_delta cm(1), r[0][0], 1e-6, 'centralizado: sobra 1 cm de cada lado'
    assert r.all? { |x| (x[3] - cm(260)).abs < 1e-6 }
    porta = [[cm(100), 0], [cm(180), 0], [cm(180), cm(210)], [cm(100), cm(210)]]
    r2 = K::Ripado.posicoes([parede, porta], cm(4), cm(2), 0, true, 'inicio')
    assert_equal 0, r2[0][0]
    cortadas = r2.select { |x| x[0] > cm(100) && x[0] + x[2] < cm(180) }
    assert cortadas.any? && cortadas.all? { |x| (x[1] - cm(210)).abs < 1e-6 && (x[3] - cm(50)).abs < 1e-6 }, 'acima da porta, só o pedaço de cima'
    deitadas = K::Ripado.posicoes([parede], cm(10), cm(5), cm(5), false, 'centro')
    assert_equal 16, deitadas.size # (260 - 10 - 10) / 15 + 1
    assert deitadas.all? { |x| (x[2] - cm(290)).abs < 1e-6 && (x[3] - cm(10)).abs < 1e-6 }
    assert_equal 3, K::Ripado.barras_necessarias([cm(260)] * 3, cm(300))
    assert_equal 2, K::Ripado.barras_necessarias([cm(150)] * 4, cm(300))
    assert_equal 2, K::Ripado.barras_necessarias([cm(400)], cm(300))
  end

  def test_grade_posicoes
    assert_equal 3, K::Grade.quantas(cm(400), cm(60), cm(120))
    assert_equal 2, K::Grade.quantas(cm(300), cm(60), cm(120))
    assert_equal 1, K::Grade.quantas(cm(50), cm(60), cm(120))
    g = K::Grade.grade_centrada(200, 150, 3, 2, 120, 120)
    assert_equal [[80.0, 90.0], [80.0, 210.0], [200.0, 90.0], [200.0, 210.0], [320.0, 90.0], [320.0, 210.0]], g
    assert_equal [[0, 50], [50, 0], [50, 50]], K::Grade.grade_a_partir(2, 2, 50, 50)
    ds = K::Grade.distancias(cm(350), 'espac' => 100)
    assert_equal [0, 100, 200, 300, 350], ds.map { |d| (d * 2.54).round }
    assert_equal [0, 100, 200, 300], K::Grade.distancias(cm(320), 'espac' => 100).map { |d| (d * 2.54).round }, 'sobra pequena no fim não ganha cópia'
    assert_equal [0, 50, 100], K::Grade.distancias(cm(100), 'por' => 'quantidade', 'qtd' => 3).map { |d| (d * 2.54).round }
  end

  def test_forro_recuo_moldura_e_placas
    sala = [[0, 0], [400, 0], [400, 300], [0, 300]]
    borda = K::Forro.recuar(sala, [3, 3, 15, 3])
    assert_in_delta (400 - 6) * (300 - 18), G.area(borda), 1e-6
    refute K::Forro.virou?(sala, borda)
    assert K::Forro.virou?(sala, K::Forro.recuar(sala, [200, 200, 200, 200]))
    K::Forro::MOLDURAS.each do |mod|
      prf = K::Forro.moldura(mod, 8)
      assert_operator G.area(prf), :>, 5, mod
      assert prf.all? { |u, v| u >= -1e-9 && v >= -1e-9 && u <= 8 + 1e-9 && v <= 8 + 1e-9 }, "#{mod} fora do quadro"
    end
    assert_equal 5, K::Forro.placas(12.0)
  end

  def test_base_numeros
    assert_equal '1.234,50', B.br(1234.5)
    assert_equal 2.5, B.num('2,5')
    assert_equal 7.0, B.num('', 7)
    assert B.lig?('true')
    refute B.lig?(nil)
    assert B.lig?(nil, true)
  end

  def test_janela_das_ferramentas_responde_erros
    r = ArqLais::Marce::Ferramentas.executar('nada', 'build', {})
    refute r['ok']
    r = ArqLais::Marce::Ferramentas.executar('grade', 'build', {})
    refute r['ok']
    assert_match(/Selecione UM grupo/, r['msg'])
  end

  # a geometria de verdade (simulador mais completo, num processo à parte para os dois não se misturarem)
  def test_ferramentas_no_sketchup_simulado
    saida = IO.popen(['ruby', File.join(__dir__, 'ferramentas_sim.rb'), err: [:child, :out]], &:read).force_encoding('UTF-8')
    assert $?.success?, saida
    assert_match(/0 failures, 0 errors/, saida)
  end

  # detalhamento (gerar M01/P01 e as cenas), em pastas temporárias
  def test_detalhamento_no_sketchup_simulado
    saida = IO.popen(['ruby', File.join(__dir__, 'detalhar_sim.rb'), err: [:child, :out]], &:read).force_encoding('UTF-8')
    assert $?.success?, saida
    assert_match(/0 failures, 0 errors/, saida)
  end

  # horas de cada projeto, com a pasta de configurações temporária
  def test_horas_no_sketchup_simulado
    saida = IO.popen(['ruby', File.join(__dir__, 'horas_sim.rb'), err: [:child, :out]], &:read).force_encoding('UTF-8')
    assert $?.success?, saida
    assert_match(/0 failures, 0 errors/, saida)
  end
end

# regras das ferragens: arquivo do plugin + cópia da Laís por cima; erro de digitação não derruba nada
class TesteRegrasFerragens < Minitest::Test
  def com_pasta
    antes = ENV['APPDATA']
    Dir.mktmpdir do |d|
      ENV['APPDATA'] = d
      ArqLais::Marce::Biblioteca.instance_variable_set(:@erro_regras, nil)
      yield
    end
  ensure
    ENV['APPDATA'] = antes
  end

  def test_regras_de_fabrica_e_copia_dela
    com_pasta do
      b = ArqLais::Marce::Biblioteca
      r = b.regras
      assert_equal 2, r['dobradicas']['quantidadePorAltura'][0]['quantidade']
      assert_equal 100, r['dobradicas']['distanciaDasPontas']
      File.write(b.arquivo_regras_usuario, "\uFEFF" + JSON.generate('dobradicas' => { 'distanciaDasPontas' => 80 }))
      r = b.regras
      assert_equal 80, r['dobradicas']['distanciaDasPontas']
      assert_equal 'reta', r['dobradicas']['tipoPorMontagem']['sobreposta'], 'o resto continua de fábrica'
      File.write(b.arquivo_regras_usuario, '{ "dobradicas": { "distanciaDasPontas": 80, } ')
      r = b.regras
      assert_equal 100, r['dobradicas']['distanciaDasPontas'], 'com erro, vale a de fábrica'
      refute_nil b.erro_regras_novo
      assert_nil b.erro_regras_novo, 'o aviso do erro aparece uma vez só'
    end
  end
end
