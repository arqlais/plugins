# Testa as ferramentas (kit/: ripado, forro, revestimento, copiar em grade, faces e peso, nome, acervo) num
# SketchUp simulado com geometria de verdade (test/sim/su_sim.rb, veio do plugin antigo).
# Roda cada ação como a janela chamaria (Ferramentas.executar) e confere o que foi criado.
# Uso: ruby test/ferramentas_sim.rb   (o ruby_test.rb também roda este arquivo)
require 'json'
require 'tmpdir'
require_relative 'sim/su_sim'
require 'minitest/autorun'

RAIZ_SIM = File.expand_path('..', __dir__)
module ArqLais
  module Marce
    VERSAO = 'teste'.freeze
    PASTA = File.join(RAIZ_SIM, 'src', 'marce')
    PASTA_UI = File.join(PASTA, 'ui')
    DICT = 'marce'.freeze
  end
end
require File.join(RAIZ_SIM, 'src', 'marce', 'util')
require File.join(RAIZ_SIM, 'src', 'marce', 'ferramentas')

class TesteFerramentasSim < Minitest::Test
  F = ArqLais::Marce::Ferramentas
  K = ArqLais::Marce::Kit

  def m; Sketchup.active_model; end
  def pt(x, y, z = 0) Geom::Point3d.new(x.cm, y.cm, z.cm) end
  def sel(*e) m.selection.clear; m.selection.add(e.flatten) end

  def setup
    Sketchup.reset_model!
    UI.answers = {}
    UI.log = []
    @avisos = []
    K.ouvinte = ->(f, r) { @avisos << [f, r] }
  end

  def teardown
    assert_equal 0, m.open_ops, 'ficou operação aberta (o Ctrl+Z não fecharia)'
  end

  def run_kit(ferr, acao, p = {})
    r = F.executar(ferr, acao, JSON.parse(JSON.generate(p)))
    JSON.parse(JSON.generate(r)) # como chega na janela
  end

  def ok!(r, oque = '')
    assert r['ok'], "#{oque} → #{r['msg']}"
    r
  end

  # piso (cm) com um pilar no meio (furo)
  def piso(w = 400, d = 300, z = 0, pilar: true)
    f = m.entities.add_face(pt(0, 0, z), pt(w, 0, z), pt(w, d, z), pt(0, d, z))
    f.reverse! if f.normal.z < 0
    if pilar
      h = m.entities.add_face(pt(180, 130, z), pt(210, 130, z), pt(210, 160, z), pt(180, 160, z))
      h.erase!
    end
    f
  end

  def caixa(x, y, z, w, d, h, ents: m.entities)
    g = ents.add_group
    f = g.entities.add_face(pt(x, y, z), pt(x + w, y, z), pt(x + w, y + d, z), pt(x, y + d, z))
    f.reverse! if f.normal.z > 0
    f.pushpull(-h.cm)
    g
  end

  def componente(nome, w, d, h, em)
    dfn = m.definitions[nome] || m.definitions.add(nome)
    if dfn.entities.to_a.empty?
      f = dfn.entities.add_face(pt(0, 0), pt(w, 0), pt(w, d), pt(0, d))
      f.reverse! if f.normal.z > 0
      f.pushpull(-h.cm)
    end
    m.entities.add_instance(dfn, Geom::Transformation.new(em))
  end

  def grupos(rx) m.entities.grep(Sketchup::ComponentInstance).select { |g| g.name.to_s =~ rx } end

  def ultima_op
    m.ops.last
  end

  # ------------------------------------------------------------------ ripado
  def test_ripado_na_parede_com_porta
    parede = m.entities.add_face(pt(0, 0, 0), pt(300, 0, 0), pt(300, 0, 260), pt(0, 0, 260))
    porta = m.entities.add_face(pt(100, 0, 0), pt(180, 0, 0), pt(180, 0, 210), pt(100, 0, 210))
    porta.erase!
    sel(parede)
    r = ok!(run_kit('ripado', 'build', 'larg' => 4, 'vao' => 2, 'prof' => 2, 'cor_ripa' => 'nogueira', 'fundo' => true))
    g = grupos(/Ripado/)
    assert_equal 1, g.size
    ripas = g[0].definition.entities.grep(Sketchup::ComponentInstance).reject { |x| x.name == 'Fundo' }
    # 50 posições; as que passam pela porta ficam só com o pedaço de cima
    assert_equal r['stats'][0][1].to_i, ripas.size
    assert_operator ripas.size, :>=, 50
    defs = ripas.map(&:definition).uniq
    assert_operator defs.size, :<=, 4, 'cada medida de ripa devia ser um componente só'
    assert defs.all? { |d| d.name.start_with?('planê.mob · ripa') }
    assert_equal 'planê.mob · ripado', g[0].layer.name
    assert ripas.all? { |x| x.material && x.material.name == 'planê.mob · ripa nogueira' }
    assert_equal ['planê.mob · ripado', :ok], ultima_op
    # nenhuma ripa por dentro do vão da porta (abaixo de 210 cm, entre 100 e 180)
    # as ripas ficam do lado da frente da face (para onde a normal aponta)
    lado = parede.normal.y
    assert ripas.all? { |x| (x.bounds.center.y * lado) > 0 }, 'ripa atrás da parede'
    dentro = ripas.count { |x| b = x.bounds; b.min.x > 100.cm + 0.01 && b.max.x < 180.cm - 0.01 && b.min.z < 200.cm }
    assert_equal 0, dentro, 'ripa atravessando a porta'
  end

  def test_ripado_segue_a_curva_do_painel_em_arco
    # painel de 120 x 200 cm com o canto de cima à direita em arco de raio 60 cm
    pts = [pt(0, 0, 0), pt(120, 0, 0), pt(120, 0, 140)]
    (1..16).each { |i| a = Math::PI / 2 * i / 16; pts << pt(60 + 60 * Math.cos(a), 0, 140 + 60 * Math.sin(a)) }
    pts << pt(0, 0, 200)
    f = m.entities.add_face(*pts)
    sel(f)
    ok!(run_kit('ripado', 'build', 'larg' => 4, 'vao' => 2, 'prof' => 2, 'recuo' => 2))
    g = grupos(/Ripado/)[0]
    curvas = g.definition.entities.grep(Sketchup::Group).select { |x| x.name == 'Ripa (na curva)' }
    retas = g.definition.entities.grep(Sketchup::ComponentInstance).reject { |x| x.is_a?(Sketchup::Group) }
    assert_operator curvas.size, :>=, 8, 'as ripas debaixo do arco são cortadas na curva'
    # cada ripa da curva chega a 2 cm (recuo) do arco, em vez de parar no ponto mais baixo
    curvas.each do |r|
      b = r.bounds
      xc = (b.min.x + b.max.x) / 2 / 1.cm
      next if xc <= 61
      topo_arco = 140 + Math.sqrt([60**2 - (xc - 60)**2, 0].max)
      assert_in_delta topo_arco - 2, b.max.z / 1.cm, 3.5, "ripa em x=#{xc.round} acompanha o arco"
    end
    # as ripas da parte reta (à esquerda) continuam inteiras, sem degrau
    ruins = retas.reject { |x| (x.bounds.max.z / 1.cm - 198).abs < 0.6 || x.bounds.max.x / 1.cm <= 62 }
    assert_empty ruins.map { |x| [x.bounds.min.x / 1.cm, x.bounds.max.x / 1.cm, x.bounds.max.z / 1.cm].map(&:round) }
  end

  # cilindro de raio 150 cm e 80 cm de altura em N segmentos (como o SketchUp desenha um círculo puxado)
  def cilindro(n, r = 150, h = 80)
    pts = Array.new(n) { |i| a = 2 * Math::PI * i / n; [r * Math.cos(a), r * Math.sin(a)] }
    Array.new(n) do |i|
      p1 = pts[i]
      p2 = pts[(i + 1) % n]
      f = m.entities.add_face(pt(p1[0], p1[1], 0), pt(p2[0], p2[1], 0), pt(p2[0], p2[1], h), pt(p1[0], p1[1], h))
      meio = Geom::Vector3d.new((p1[0] + p2[0]) / 2, (p1[1] + p2[1]) / 2, 0)
      f.reverse! if f.normal.dot(meio) < 0
      f
    end
  end

  def centros_angulares(g)
    g.definition.entities.grep(Sketchup::ComponentInstance).reject { |x| x.name == 'Fundo' }.map do |x|
      c = x.bounds.center
      Math.atan2(c.y, c.x) % (2 * Math::PI)
    end.sort
  end

  def test_ripado_no_cilindro_divide_as_ripas_por_igual_em_qualquer_numero_de_segmentos
    [24, 52, 96].each do |n|
      Sketchup.reset_model!
      sel(cilindro(n))
      r = ok!(run_kit('ripado', 'build', 'larg' => 4, 'vao' => 2, 'prof' => 2))
      assert_match(/superfície/, r['msg'])
      g = grupos(/Ripado/)
      assert_equal 1, g.size, "#{n} segmentos: um ripado só para a superfície inteira"
      ang = centros_angulares(g[0])
      # perímetro do polígono (≈ 942 cm), passo 6 cm → 156 ou 157 ripas, todas com o mesmo espaço
      assert_equal (2 * n * 150 * Math.sin(Math::PI / n) / 6).round, ang.size, "#{n} segmentos"
      difs = ang.each_cons(2).map { |a, b| b - a } << (ang[0] + 2 * Math::PI - ang[-1])
      assert_operator difs.max - difs.min, :<, 0.004, "#{n} segmentos: espaço igual entre as ripas (#{difs.min.round(4)}..#{difs.max.round(4)} rad)"
      # todas de pé, inteiras na altura
      g[0].definition.entities.grep(Sketchup::ComponentInstance).each { |x| assert_in_delta 80, (x.bounds.max.z - x.bounds.min.z) / 1.cm, 0.6 }
    end
  end

  def test_ripado_deitado_no_cilindro_da_a_volta_inteira
    sel(cilindro(52))
    ok!(run_kit('ripado', 'build', 'sentido' => 'horizontal', 'larg' => 4, 'vao' => 2, 'prof' => 2))
    g = grupos(/Ripado/)[0]
    zs = g.definition.entities.grep(Sketchup::ComponentInstance).map { |x| (x.bounds.min.z / 1.cm).round(1) }
    # 13 fileiras, cada uma com um pedaço em cada um dos 52 segmentos
    assert_equal 13, zs.uniq.size
    zs.tally.each_value { |c| assert_equal 52, c }
  end

  # ilha 200 x 100 cm, 90 cm de altura, com os 4 cantos arredondados R20 (8 segmentos cada), num grupo
  def ilha(ents = m.entities)
    g = ents.add_group
    cs = [[180, 80, 0], [20, 80, 90], [20, 20, 180], [180, 20, 270]]
    contorno = cs.flat_map { |cx, cy, a0| (0..8).map { |i| a = (a0 + 90.0 * i / 8) * Math::PI / 180; [cx + 20 * Math.cos(a), cy + 20 * Math.sin(a)] } }
    contorno = contorno.each_with_object([]) { |q, acc| acc << q unless acc.last && (acc.last[0] - q[0]).abs < 1e-6 && (acc.last[1] - q[1]).abs < 1e-6 }
    n = contorno.size
    n.times do |i|
      p1 = contorno[i]
      p2 = contorno[(i + 1) % n]
      f = g.entities.add_face(pt(p1[0], p1[1], 0), pt(p2[0], p2[1], 0), pt(p2[0], p2[1], 90), pt(p1[0], p1[1], 90))
      f.reverse! if f.normal.dot(Geom::Vector3d.new((p1[0] + p2[0]) / 2 - 100, (p1[1] + p2[1]) / 2 - 50, 0)) < 0
    end
    topo = g.entities.add_face(*contorno.map { |x, y| pt(x, y, 90) })
    topo.reverse! if topo.normal.z < 0
    g
  end

  def ripas_de_pe(g)
    g.definition.entities.grep(Sketchup::ComponentInstance).reject { |x| x.name == 'Fundo' }.select { |x| (x.bounds.max.z - x.bounds.min.z) > 50.cm }
  end

  def passos_na_volta(ripas)
    cs = ripas.map { |x| c = x.bounds.center; [c.x / 1.cm, c.y / 1.cm] }.sort_by { |x, y| Math.atan2(y - 50, x - 100) }
    cs.each_with_index.map { |q, i| r = cs[(i + 1) % cs.size]; Math.hypot(r[0] - q[0], r[1] - q[1]) }
  end

  def test_ripado_clicando_num_segmento_da_curva_da_ilha_faz_a_volta_inteira
    g = ilha
    seg = g.entities.grep(Sketchup::Face).find { |f| c = f.bounds.center; f.normal.z.abs < 0.1 && c.x / 1.cm > 190 && c.y / 1.cm > 85 }
    assert seg, 'segmento do canto'
    assert_operator seg.bounds.diagonal, :>, 0
    ok!(run_kit('ripado', 'pick', 'larg' => 4, 'vao' => 2, 'prof' => 2))
    m.tool.instance_variable_get(:@ao_clicar).call(seg, g.transformation, seg.bounds.center)
    assert @avisos.last[1]['ok'], @avisos.last[1]['msg']
    rg = grupos(/Ripado/)
    assert_equal 1, rg.size
    ripas = ripas_de_pe(rg[0])
    perim = 2 * (160 + 60) + 4 * 8 * 2 * 20 * Math.sin(Math::PI / 32)
    assert_equal (perim / 6).round, ripas.size, 'a volta inteira, retas e curvas'
    ps = passos_na_volta(ripas)
    assert_operator ps.max - ps.min, :<, 0.7, "espaço igual na reta e na curva (#{ps.min.round(2)}..#{ps.max.round(2)} cm)"
    # tem ripa em cada canto arredondado
    [[200, 100], [0, 100], [0, 0], [200, 0]].each do |cx, cy|
      perto = ripas.count { |x| c = x.bounds.center; Math.hypot(c.x / 1.cm - (cx == 0 ? 6 : 194), c.y / 1.cm - (cy == 0 ? 6 : 94)) < 12 }
      assert_operator perto, :>=, 3, "ripas no canto #{cx},#{cy}"
    end
  end

  def test_ripado_na_ilha_selecionada_como_grupo_dentro_de_grupo
    fora = m.entities.add_group
    ilha(fora.entities)
    sel(fora)
    r = ok!(run_kit('ripado', 'build', 'larg' => 4, 'vao' => 2, 'prof' => 2))
    assert_match(/superfície/, r['msg'])
    ripas = grupos(/Ripado/).flat_map { |gg| ripas_de_pe(gg) }
    ps = passos_na_volta(ripas)
    assert_operator ps.max - ps.min, :<, 0.7
  end

  def test_ripado_do_inicio_ao_fim_ajusta_so_o_espaco
    # parede de 100 cm, ripa 4 + espaço 2 → 17 ripas com espaço 2 cm fecha em 100 (17·4 + 16·2 = 100)
    # parede de 103 cm: o mais perto é 18 ripas com espaço 1,82 cm (ripa continua 4 cm)
    [[100, 17, 2.0], [103, 18, 31.0 / 17]].each do |w, n, vao|
      Sketchup.reset_model!
      f = m.entities.add_face(pt(0, 0, 0), pt(w, 0, 0), pt(w, 0, 260), pt(0, 0, 260))
      sel(f)
      r = ok!(run_kit('ripado', 'build', 'larg' => 4, 'vao' => 2, 'prof' => 2, 'alinhar' => 'ajustar'))
      rs = grupos(/Ripado/)[0].definition.entities.grep(Sketchup::ComponentInstance).sort_by { |x| x.bounds.min.x }
      assert_equal n, rs.size, "parede de #{w}"
      assert_in_delta 0, rs.first.bounds.min.x / 1.cm, 0.01, 'a primeira encosta no começo'
      assert_in_delta w, rs.last.bounds.max.x / 1.cm, 0.01, 'a última encosta no fim'
      rs.each { |x| assert_in_delta 4, (x.bounds.max.x - x.bounds.min.x) / 1.cm, 0.01, 'largura da ripa não muda' }
      rs.each_cons(2) { |a, b| assert_in_delta vao, (b.bounds.min.x - a.bounds.max.x) / 1.cm, 0.01 }
      assert(r['stats'].any? { |k, _| k == 'espaço entre ripas' }) if vao != 2.0
    end
  end

  def test_ripado_na_ilha_com_faces_viradas_e_curvas_em_grupos_separados
    # como vem de muitos modelos: as faces retas viradas ao contrário e cada canto curvo num grupo próprio
    g = ilha
    vir = g.entities.grep(Sketchup::Face).select { |f| f.normal.z.abs < 0.1 && [f.bounds.max.x - f.bounds.min.x, f.bounds.max.y - f.bounds.min.y].max / 1.cm > 50 }
    assert_equal 4, vir.size
    vir.each(&:reverse!)
    fora = m.entities.add_group
    [g].each { |x| x }
    sel(g)
    r = ok!(run_kit('ripado', 'build', 'larg' => 4, 'vao' => 2, 'prof' => 2))
    assert_match(/superfície/, r['msg'])
    ripas = grupos(/Ripado/).flat_map { |gg| ripas_de_pe(gg) }
    ps = passos_na_volta(ripas)
    assert_operator ps.max - ps.min, :<, 0.7, "espaço igual (#{ps.min.round(2)}..#{ps.max.round(2)})"
    # todas para fora da ilha
    ripas.each do |x|
      c = x.bounds.center
      dentro = c.x / 1.cm > 1 && c.x / 1.cm < 199 && c.y / 1.cm > 1 && c.y / 1.cm < 99
      cx, cy = [[c.x / 1.cm, 20].max, 180].min, [[c.y / 1.cm, 20].max, 80].min
      dist = Math.hypot(c.x / 1.cm - cx, c.y / 1.cm - cy)
      refute(dentro && dist < 19.5, "ripa para dentro em #{(c.x / 1.cm).round},#{(c.y / 1.cm).round}")
    end
    fora.erase! if fora.valid?
  end

  def test_ripado_na_ilha_com_os_cantos_curvos_em_grupos_proprios
    g = ilha
    # leva os segmentos curvos de cada canto para um grupo próprio dentro da ilha
    curvas = g.entities.grep(Sketchup::Face).select { |f| f.normal.z.abs < 0.1 && [f.bounds.max.x - f.bounds.min.x, f.bounds.max.y - f.bounds.min.y].max / 1.cm < 10 }
    assert_equal 32, curvas.size
    [[1, 1], [-1, 1], [-1, -1], [1, -1]].each do |sx, sy|
      cg = g.entities.add_group
      curvas.select { |f| c = f.bounds.center; (c.x / 1.cm - 100) * sx > 0 && (c.y / 1.cm - 50) * sy > 0 }.each do |f|
        q = f.outer_loop.vertices.map(&:position)
        nf = cg.entities.add_face(*q)
        nf.reverse! if nf.normal.dot(f.normal) < 0
        f.erase!
      end
    end
    sel(g)
    r = ok!(run_kit('ripado', 'build', 'larg' => 4, 'vao' => 2, 'prof' => 2))
    assert_match(/superfície/, r['msg'])
    ripas = grupos(/Ripado/).flat_map { |gg| ripas_de_pe(gg) }
    ps = passos_na_volta(ripas)
    assert_operator ps.max - ps.min, :<, 0.7, "espaço igual (#{ps.min.round(2)}..#{ps.max.round(2)})"
  end

  def test_ripado_liga_a_curva_que_comeca_mais_alto_que_a_parte_reta
    # parte reta do piso ao topo; os segmentos da curva começam 10 cm acima (rodapé recuado embaixo)
    m.entities.add_face(pt(0, 0, 0), pt(100, 0, 0), pt(100, 0, 90), pt(0, 0, 90))
    ang = (1..6).map { |i| i * 15 * Math::PI / 180 }
    x, y = 100.0, 0.0
    ang.each do |a|
      nx = x + 5 * Math.cos(a)
      ny = y + 5 * Math.sin(a)
      m.entities.add_face(pt(x, y, 10), pt(nx, ny, 10), pt(nx, ny, 90), pt(x, y, 90))
      x, y = nx, ny
    end
    sel(m.entities.grep(Sketchup::Face))
    r = ok!(run_kit('ripado', 'build', 'larg' => 4, 'vao' => 2, 'prof' => 2))
    assert_match(/superfície/, r['msg'])
    assert_equal 1, grupos(/Ripado/).size
    rs = ripas_de_pe(grupos(/Ripado/)[0])
    assert_operator rs.count { |q| q.bounds.center.x / 1.cm > 101 }, :>=, 3, 'tem ripa na curva'
  end

  # ilha em que as partes retas são um grupo e cada canto curvo é OUTRO grupo ao lado (irmãos no modelo)
  def ilha_em_pedacos
    g = ilha
    curvas = g.entities.grep(Sketchup::Face).select { |f| f.normal.z.abs < 0.1 && [f.bounds.max.x - f.bounds.min.x, f.bounds.max.y - f.bounds.min.y].max / 1.cm < 10 }
    [[1, 1], [-1, 1], [-1, -1], [1, -1]].each do |sx, sy|
      cg = m.entities.add_group
      cg.name = 'canto'
      curvas.select { |f| c = f.bounds.center; (c.x / 1.cm - 100) * sx > 0 && (c.y / 1.cm - 50) * sy > 0 }.each do |f|
        q = f.outer_loop.vertices.map(&:position)
        nf = cg.entities.add_face(*q)
        nf.reverse! if nf.normal.dot(f.normal) < 0
        f.erase!
      end
    end
    g
  end

  def test_ripado_clicando_na_parte_reta_pega_a_curva_que_esta_em_outro_grupo
    g = ilha_em_pedacos
    reta = g.entities.grep(Sketchup::Face).find { |f| f.normal.z.abs < 0.1 && (f.bounds.max.x - f.bounds.min.x) / 1.cm > 100 }
    ok!(run_kit('ripado', 'pick', 'larg' => 2, 'vao' => 2, 'prof' => 1.5))
    m.tool.instance_variable_get(:@ao_clicar).call(reta, g.transformation, reta.bounds.center)
    assert @avisos.last[1]['ok'], @avisos.last[1]['msg']
    assert_match(/superfície/, @avisos.last[1]['msg'])
    ripas = grupos(/Ripado/).flat_map { |gg| ripas_de_pe(gg) }
    perim = 2 * (160 + 60) + 4 * 8 * 2 * 20 * Math.sin(Math::PI / 32)
    assert_equal (perim / 4).round, ripas.size
    ps = passos_na_volta(ripas)
    assert_operator ps.max - ps.min, :<, 0.7, "espaço igual (#{ps.min.round(2)}..#{ps.max.round(2)})"
  end

  def test_ripado_na_selecao_so_do_grupo_das_retas_tambem_pega_as_curvas_ao_lado
    g = ilha_em_pedacos
    sel(g)
    r = ok!(run_kit('ripado', 'build', 'larg' => 2, 'vao' => 2, 'prof' => 1.5))
    assert_match(/superfície/, r['msg'])
    ripas = grupos(/Ripado/).flat_map { |gg| ripas_de_pe(gg) }
    ps = passos_na_volta(ripas)
    assert_operator ps.max - ps.min, :<, 0.7
  end

  def test_ripado_numa_face_nao_invade_a_vizinha_do_mesmo_plano
    a = m.entities.add_face(pt(0, 0, 0), pt(100, 0, 0), pt(100, 0, 260), pt(0, 0, 260))
    m.entities.add_face(pt(100, 0, 0), pt(250, 0, 0), pt(250, 0, 260), pt(100, 0, 260))
    sel(a)
    ok!(run_kit('ripado', 'build', 'larg' => 4, 'vao' => 2, 'prof' => 2))
    rs = grupos(/Ripado/).flat_map { |gg| gg.definition.entities.grep(Sketchup::ComponentInstance) }
    assert_operator rs.map { |x| x.bounds.max.x / 1.cm }.max, :<=, 100.1
  end

  def test_ripado_em_paredes_em_l_continua_face_por_face
    a = m.entities.add_face(pt(0, 0, 0), pt(300, 0, 0), pt(300, 0, 260), pt(0, 0, 260))
    b = m.entities.add_face(pt(300, 0, 0), pt(300, 200, 0), pt(300, 200, 260), pt(300, 0, 260))
    sel(a, b)
    ok!(run_kit('ripado', 'build', 'larg' => 4, 'vao' => 2, 'prof' => 2))
    assert_equal 2, grupos(/Ripado/).size, 'canto de 90° não é curva'
  end

  def test_ripado_clicando_na_face_dentro_de_grupo
    g = m.entities.add_group
    f = g.entities.add_face(pt(0, 0, 0), pt(200, 0, 0), pt(200, 0, 250), pt(0, 0, 250))
    r = ok!(run_kit('ripado', 'pick', 'sentido' => 'horizontal', 'larg' => 10, 'vao' => 5))
    assert r['clicando']
    assert_kind_of K::Pickers::FacePicker, m.tool
    m.tool.instance_variable_get(:@ao_clicar).call(f, g.transformation, pt(100, 0, 100))
    assert_equal 'ripado', @avisos.last[0]
    assert @avisos.last[1]['ok'], @avisos.last[1]['msg']
    assert_equal 1, grupos(/Ripado/).size
  end

  def test_ripado_sem_face_avisa
    r = run_kit('ripado', 'build', {})
    refute r['ok']
    assert_match(/Selecione a face/, r['msg'])
  end

  # ------------------------------------------------------------------ forro
  def test_forro_rebaixado_tabica_cortineiro_sanca_moldura
    f = piso(pilar: false)
    sel(f)
    a = ok!(run_kit('forro', 'build', {}))
    g = m.entities.grep(Sketchup::ComponentInstance).last
    assert_in_delta 260, g.bounds.min.z * 2.54, 0.1
    placa = g.definition.entities.grep(Sketchup::ComponentInstance).find { |x| x.name.to_s.empty? && x.bounds.depth < 2.cm }
    assert placa, 'placa do forro não criada'
    assert_in_delta 3, placa.bounds.min.x * 2.54, 0.05, 'o forro não recuou 3 cm da parede (tabica)'
    assert g.definition.entities.grep(Sketchup::ComponentInstance).any? { |x| x.name == 'Tabica' }
    assert_equal 'planê.mob · forro', g.layer.name
    assert_equal 'planê.mob · gesso', g.material.name
    janela = f.edges.find { |e| e.start.position.y.abs < 0.01 && e.end.position.y.abs < 0.01 }
    sel(f, janela)
    b = ok!(run_kit('forro', 'build', 'cortineiro' => true, 'cort_larg' => 15))
    g2 = m.entities.grep(Sketchup::ComponentInstance).last
    placa2 = g2.definition.entities.grep(Sketchup::ComponentInstance).find { |x| x.name.to_s.empty? && x.bounds.depth < 2.cm }
    assert_in_delta 15, placa2.bounds.min.y * 2.54, 0.05, 'cortineiro não recuou 15 cm'
    assert_in_delta 3, placa2.bounds.min.x * 2.54, 0.05, 'a tabica dos outros lados sumiu'
    assert b['stats'].any? { |s| s[0] == 'cortineiro' && s[1] == '4,00 m' }, b['stats'].inspect
    sel(f)
    ok!(run_kit('forro', 'build', 'tipo' => 'sanca', 'sanca_tipo' => 'aberta'))
    %w[reta chanfro cove degrau classica].each do |mod|
      sel(f)
      r = ok!(run_kit('forro', 'build', 'tipo' => 'moldura', 'mold_modelo' => mod, 'mold_tam' => 8))
      assert r['stats'].any? { |s| s[0] == 'moldura' && s[1] == '14,00 m' }, "#{mod}: #{r['stats'].inspect}"
    end
    assert a['stats'].any? { |s| s[0] == 'área de forro' }
  end

  def test_forro_cortineiro_sem_linha_avisa_e_recuo_grande_desfaz
    f = piso(100, 100, pilar: false)
    sel(f)
    r = run_kit('forro', 'build', 'cortineiro' => true)
    refute r['ok']
    assert_match(/linha do piso/, r['msg'])
    r2 = run_kit('forro', 'build', 'tab_larg' => 80)
    refute r2['ok'], 'recuo maior que o ambiente devia dar erro'
    assert_match(/recuo/, r2['msg'])
    # no SketchUp o abort_operation desfaz o que foi desenhado (o simulador só marca)
    assert_equal ['planê.mob · forro', :desfeita], ultima_op
    sel(f)
    r3 = run_kit('forro', 'build', 'tipo' => 'sanca', 'sanca_larg' => 60)
    refute r3['ok'], 'sanca larga demais devia dar erro'
  end

  # ------------------------------------------------------------------ revestimento
  def test_revestimento_padroes_no_piso_com_pilar
    f = piso
    sel(f)
    s = ok!(run_kit('revestimento', 'surface'))
    assert_equal 1, s['superficie']['faces']
    K::Revestimento::PADROES.each do |pad|
      e = ok!(run_kit('revestimento', 'estimate', 'padrao' => pad, 'pc' => 60, 'pl' => 20), "estimar #{pad}")
      assert e['est'].size >= 4, "#{pad}: sem estimativa"
    end
    ok!(run_kit('revestimento', 'build', 'padrao' => 'espinha', 'pc' => 60, 'pl' => 15))
    g = grupos(/Paginação de piso/)
    assert_equal 1, g.size
    assert_equal 'planê.mob · piso', g[0].layer.name
    base = g[0].definition.entities.grep(Sketchup::ComponentInstance).find { |x| x.name == 'Rejunte' }
    assert base, 'sem rejunte'
    furos = base.definition.entities.grep(Sketchup::Face).map { |x| x.loops.size - 1 }.max
    assert_operator furos.to_i, :>=, 1, 'o rejunte não ficou com o furo do pilar'
    assert_operator g[0].definition.entities.grep(Sketchup::Face).size, :>, 50
  end

  def test_revestimento_editar_paginacao_existente
    f = piso
    sel(f)
    ok!(run_kit('revestimento', 'build', 'padrao' => 'horizontal'))
    g = grupos(/Paginação/)[0]
    sel(g)
    e = ok!(run_kit('revestimento', 'edit'))
    assert_equal 'horizontal', e['valores']['padrao']
    assert e['superficie']['editando']
    sel(g)
    ok!(run_kit('revestimento', 'build', 'padrao' => 'chevron', 'pc' => 60, 'pl' => 15))
    gs = grupos(/Paginação/)
    assert_equal 1, gs.size, 'devia trocar a paginação, não fazer outra'
    assert_equal 'chevron', JSON.parse(gs[0].get_attribute('marce', 'opcoes'))['padrao']
  end

  def test_revestimento_parede_texturas_junta_seca_e_pedras
    dir = Dir.mktmpdir('kit_sim')
    parede = m.entities.add_face(pt(0, 0, 0), pt(300, 0, 0), pt(300, 0, 260), pt(0, 0, 260))
    sel(parede)
    imgs = (1..3).map { |i| File.join(dir, "madeira#{i}.jpg").tap { |x| File.write(x, 'jpg') } }
    UI.answers[:openpanel] = imgs[0]
    a = ok!(run_kit('revestimento', 'add_image', {}))
    assert_equal [imgs[0]], a['valores']['texturas']
    ok!(run_kit('revestimento', 'build', 'padrao' => 'tijolo', 'pc' => 30, 'pl' => 7.5, 'acabamento' => 'reto', 'texturas' => imgs))
    g = grupos(/Paginação de parede/)[0]
    assert g, 'paginação de parede não criada'
    fs = g.definition.entities.grep(Sketchup::Face)
    assert fs.count { |x| x.material && x.material.texture } > 0, 'as imagens não foram aplicadas'
    assert_operator fs.map(&:material).compact.map(&:name).uniq.size, :>=, 3, 'o sorteio não usou as 3 imagens'
    parede2 = m.entities.add_face(pt(0, 500, 0), pt(300, 500, 0), pt(300, 500, 260), pt(0, 500, 260))
    sel(parede2)
    ok!(run_kit('revestimento', 'build', 'seca' => true, 'mostrar_rej' => false))
    %w[relevo chanfrado rustico].each do |acab|
      Sketchup.reset_model!
      f = piso(pilar: false)
      sel(f)
      ok!(run_kit('revestimento', 'build', 'padrao' => 'organica', 'pc' => 40, 'pl' => 30, 'rej' => 10, 'acabamento' => acab, 'var' => 6, 'chanfro' => 4, 'esp' => 15))
      tops = grupos(/Paginação/)[0].definition.entities.grep(Sketchup::Face).select { |x| x.normal.z > 0.9 }
      alturas = tops.map { |x| (x.bounds.max.z * 25.4).round(1) }.uniq
      assert alturas.size > (acab == 'chanfrado' ? 0 : 5), "#{acab}: as alturas não variam"
      assert(acab != 'rustico' || tops.count { |x| x.normal.z < 0.99999 } > 5, 'rústico sem inclinação')
    end
  end

  def test_revestimento_ponto_inicial_giro_e_clicar_na_face
    f = piso(pilar: false)
    ok!(run_kit('revestimento', 'pick', {}))
    m.tool.instance_variable_get(:@ao_clicar).call(f, IDENTITY, f.bounds.center)
    assert_equal 1, @avisos.last[1]['superficie']['faces']
    ok!(run_kit('revestimento', 'origin', {}))
    m.tool.instance_variable_set(:@pts, [pt(30, 30)])
    m.tool.terminar
    v = @avisos.last[1]['valores']
    assert_equal 'ponto', v['inicio']
    sel(f)
    ok!(run_kit('revestimento', 'rotate', {}))
    m.tool.instance_variable_set(:@pts, [pt(0, 0), pt(100, 100)])
    m.tool.terminar
    ang = @avisos.last[1]['valores']['ang']
    assert_in_delta 45, ang, 0.5
    sel(f)
    ok!(run_kit('revestimento', 'build', v.merge('ang' => ang)))
  end

  # ------------------------------------------------------------------ copiar em grade
  def test_copiar_luminarias_no_forro_e_cadeiras_no_caminho
    forro = m.entities.add_face(pt(0, 0, 260), pt(400, 0, 260), pt(400, 300, 260), pt(0, 300, 260))
    forro.reverse! if forro.normal.z > 0
    lum = componente('Spot', 10, 10, 8, pt(20, 20, 252))
    sel(lum, forro)
    r = ok!(run_kit('grade', 'build', 'modo' => 'grade', 'esp_x' => 120, 'esp_y' => 120, 'margem' => 60))
    spots = m.entities.grep(Sketchup::ComponentInstance).select { |i| i.definition.name == 'Spot' }
    assert_equal 7, spots.size, '6 cópias + o original'
    assert_equal [260.0], spots.drop(1).map { |i| (i.bounds.max.z * 2.54).round(1) }.uniq, 'spots fora do forro'
    assert_equal 6, m.selection.to_a.size
    assert_match(/6 cópia/, r['msg'])
    cad = componente('Cadeira', 45, 50, 90, pt(0, 0))
    es = m.entities.add_edges(pt(0, 400), pt(300, 400), pt(300, 600))
    sel(cad, es)
    ok!(run_kit('grade', 'build', 'modo' => 'caminho', 'espac' => 100))
    cads = m.entities.grep(Sketchup::ComponentInstance).select { |i| i.definition.name == 'Cadeira' }
    assert_equal 7, cads.size, '6 cadeiras + o original'
    sel(cad, es)
    ok!(run_kit('grade', 'build', 'modo' => 'caminho', 'por' => 'quantidade', 'qtd' => 4, 'apagar' => true))
    refute cad.valid?, 'o original devia sair'
    # só o objeto: colunas × linhas
    vaso = componente('Vaso', 30, 30, 40, pt(1000, 0))
    sel(vaso)
    ok!(run_kit('grade', 'build', 'modo' => 'grade', 'colunas' => 3, 'linhas' => 2, 'esp_x' => 50, 'esp_y' => 50))
    assert_equal 6, m.entities.grep(Sketchup::ComponentInstance).count { |i| i.definition.name == 'Vaso' }
  end

  def test_copiar_sem_objeto_avisa
    r = run_kit('grade', 'build', {})
    refute r['ok']
  end

  # ------------------------------------------------------------------ faces e peso
  def test_faces_caixa_do_avesso_e_piso_de_costas
    g = caixa(0, 0, 0, 100, 100, 100)
    g.definition.entities.grep(Sketchup::Face).each(&:reverse!)
    f = m.entities.add_face(pt(200, 0), pt(400, 0), pt(400, 200), pt(200, 200))
    f.reverse! if f.normal.z > 0
    f.back_material = m.materials.add('Porcelanato')
    m.selection.clear
    r = ok!(run_kit('faces', 'fix_faces', 'pintura' => true))
    fs = g.definition.entities.grep(Sketchup::Face)
    vol = fs.sum { |x| q = x.vertices[0].position; n = x.normal; x.area * (q.x * n.x + q.y * n.y + q.z * n.z) }
    assert vol > 0, 'a caixa continuou do avesso'
    assert f.normal.z > 0, 'o piso continuou de costas'
    assert_equal 'Porcelanato', f.material.name
    assert_equal ['planê.mob · corrigir faces', :ok], ultima_op
    assert r['stats'].any? { |s| s[0] == 'faces viradas' && s[1].to_i > 0 }
  end

  def test_peso_analisar_limpar_caixa_e_voltar
    piso
    m.entities.add_line(pt(900, 0), pt(950, 0))
    m.materials.add('Sem uso')
    s = ok!(run_kit('faces', 'scan'))
    assert s['stats'].any? { |x| x[2] == false }, 'devia apontar algo'
    ok!(run_kit('faces', 'clean', 'purge' => true, 'loose' => true))
    assert_equal 0, m.entities.grep(Sketchup::Edge).count { |e| e.faces.empty? }, 'linha solta não saiu'

    arv = m.definitions.add('Árvore pesada')
    20.times { |k| x = arv.entities.add_face([k * 10, 0, 0], [k * 10 + 5, 0, 0], [k * 10, 5, 0]); x.pushpull(30) if x && k.even? }
    sofa = m.definitions.add('Sofá')
    sofa.entities.add_face([0, 0, 0], [80, 0, 0], [80, 30, 0], [0, 30, 0])
    arvs = (0..4).map { |k| m.entities.add_instance(arv, Geom::Transformation.new(pt(k * 300, 0))) }
    m.entities.add_instance(sofa, IDENTITY)
    hv = ok!(run_kit('faces', 'heavy'))
    assert_equal 'Árvore pesada', hv['pesados'][0][0]
    ok!(run_kit('faces', 'select_heavy', 'def' => 'Árvore pesada'))
    assert_equal 5, m.selection.to_a.size
    bb0 = arvs[0].bounds
    ok!(run_kit('faces', 'proxy', 'todas' => true))
    assert arvs.all? { |i| i.definition.name.start_with?('planê.mob caixa') }
    bb1 = arvs[0].bounds
    assert_operator bb0.min.distance(bb1.min) + bb0.max.distance(bb1.max), :<, 0.01, 'a caixa mudou de tamanho ou lugar'
    ok!(run_kit('faces', 'clean', 'purge' => true))
    assert m.definitions['Árvore pesada'], 'limpar apagou o original guardado na caixa'
    ok!(run_kit('faces', 'unproxy'))
    assert arvs.all? { |i| i.definition.name == 'Árvore pesada' }
    assert m.definitions.none? { |d| d.name.start_with?('planê.mob caixa') }
  end

  def test_movel_da_plane_nao_vira_caixa
    g = caixa(0, 0, 0, 60, 60, 60)
    g.set_attribute('marce', 'spec', '{}')
    sel(g)
    r = run_kit('faces', 'proxy', {})
    refute r['ok']
    assert_match(/planê\.mob/, r['msg'])
    assert m.entities.to_a.include?(g)
  end

  # ------------------------------------------------------------------ nome em letras de feltro
  def letras_de(g) g.definition.entities.grep(Sketchup::ComponentInstance) end

  def test_nome_na_origem_letras_soltas_alternando
    r = ok!(run_kit('nome', 'build', 'texto' => '  Ana  Lu ', 'alt' => 20, 'esp' => 1, 'espaco' => 2, 'cores' => 'alternar', 'cor1' => 'rose', 'cor2' => 'salvia'))
    g = grupos(/\ANome/)
    assert_equal 1, g.size
    assert_equal 'Nome · Ana Lu', g[0].name
    assert_equal 'planê.mob · decoração', g[0].layer.name
    assert_equal ['planê.mob · nome em letras de feltro', :ok], ultima_op
    letras = letras_de(g[0])
    assert_equal 5, letras.size, 'uma peça por letra (os espaços não viram peça)'
    assert_equal '5', r['stats'][0][1]
    nomes = letras.sort_by { |l| l.bounds.min.x }.map { |l| l.material.name }
    assert_equal ['planê.mob · feltro rosé', 'planê.mob · feltro sálvia'] * 2 + ['planê.mob · feltro rosé'], nomes
    # nada sobreposto: cada letra começa depois da anterior, com o espaço pedido
    caixas = letras.map(&:bounds).sort_by { |b| b.min.x }
    caixas.each_cons(2) { |a, b| assert_operator b.min.x, :>=, a.max.x + 2.cm - 0.001, 'letras encostadas ou sobrepostas' }
    # no grupo: meio do nome na origem e o fundo das letras na parede (z = 0)
    xs = caixas.map { |b| [b.min.x, b.max.x] }.flatten
    assert_in_delta 0, (xs.min + xs.max) / 2, 0.001
    assert caixas.all? { |b| b.min.z.abs < 0.001 }, 'letra fora do plano da parede'
    # no modelo: em pé, de frente (para -y), com a altura e a espessura pedidas
    bb = g[0].bounds
    assert_in_delta 20.cm, bb.depth, 0.01
    assert_in_delta 1.cm + 1.mm, -bb.min.y, 0.01, 'o feltro devia sair 1 mm da parede, para a frente'
    assert m.selection.to_a.include?(g[0]), 'o nome feito fica selecionado'
  end

  def test_nome_clicando_na_parede_dentro_de_grupo
    w = m.entities.add_group
    f = w.entities.add_face(pt(0, 0, 0), pt(300, 0, 0), pt(300, 0, 260), pt(0, 0, 260))
    r = ok!(run_kit('nome', 'pick', 'texto' => 'Bia', 'alt' => 30))
    assert r['clicando']
    assert_kind_of K::Pickers::FacePicker, m.tool
    m.tool.instance_variable_get(:@ao_clicar).call(f, w.transformation, pt(150, 0, 140))
    assert_equal 'nome', @avisos.last[0]
    assert @avisos.last[1]['ok'], @avisos.last[1]['msg']
    g = grupos(/\ANome/)[0]
    c = g.bounds.center
    assert_in_delta 150.cm, c.x, 0.01, 'o meio do nome devia ficar no ponto clicado'
    assert_in_delta 140.cm, c.z, 0.01
    lado = f.normal.y
    assert_operator c.y * lado, :>, 0, 'nome atrás da parede'
  end

  def test_nome_selecionado_atualiza_no_mesmo_lugar
    ok!(run_kit('nome', 'build', 'texto' => 'Leo', 'alt' => 20))
    g = grupos(/\ANome/)[0]
    g.transformation = Geom::Transformation.translation(Geom::Vector3d.new(50.cm, 0, 120.cm))
    sel(g)
    assert F.resumo_selecao(m)['nome'], 'a janela devia saber que é um nome'
    v = ok!(run_kit('nome', 'edit'))['valores']
    assert_equal 'Leo', v['texto']
    ok!(run_kit('nome', 'update', v.merge('texto' => 'Leonardo', 'cores' => 'colorido', 'cor1' => 'mostarda')))
    assert_equal 1, grupos(/\ANome/).size, 'atualizar não pode criar outro nome'
    assert_equal 'Nome · Leonardo', g.name
    assert_equal 8, letras_de(g).size
    cores = letras_de(g).sort_by { |l| l.bounds.min.x }.map { |l| l.material.name.sub('planê.mob · feltro ', '') }
    assert_equal %w[mostarda sálvia terracota azul-petróleo], cores.first(4)
    assert_in_delta 50.cm, g.transformation.origin.x, 0.001, 'saiu do lugar'
    assert_equal ['planê.mob · atualizar nome', :ok], ultima_op
    # build com o nome selecionado também atualiza (não duplica)
    ok!(run_kit('nome', 'build', v.merge('texto' => 'Léo', 'pecas' => 'inteiro')))
    assert_equal 1, grupos(/\ANome/).size
    assert_equal 1, letras_de(g).size, 'palavra inteira é uma peça só'
  end

  def test_nome_no_meio_da_face_selecionada
    f = m.entities.add_face(pt(0, 0, 0), pt(200, 0, 0), pt(200, 0, 100), pt(0, 0, 100))
    sel(f)
    ok!(run_kit('nome', 'build', 'texto' => 'Sol'))
    c = grupos(/\ANome/)[0].bounds.center
    assert_in_delta 100.cm, c.x, 0.01
    assert_in_delta 50.cm, c.z, 0.01
  end

  def test_nome_vazio_ou_comprido_avisa_e_nao_mexe
    r = run_kit('nome', 'build', 'texto' => '   ')
    refute r['ok']
    assert_match(/Escreva o nome/, r['msg'])
    r = run_kit('nome', 'build', 'texto' => 'a' * 31)
    refute r['ok']
    assert_match(/até 30/, r['msg'])
    assert_empty grupos(/\ANome/)
    r = run_kit('nome', 'update', 'texto' => 'Ana')
    refute r['ok']
  end

  # ------------------------------------------------------------------ acervo de decoração
  def com_pasta_acervo
    Dir.mktmpdir('acervo') do |d|
      antes = ENV['APPDATA']
      ENV['APPDATA'] = d
      begin
        yield File.join(d, 'marce', 'acervo')
      ensure
        ENV['APPDATA'] = antes
      end
    end
  end

  def test_acervo_guarda_sem_mexer_no_modelo_e_coloca
    com_pasta_acervo do |dir|
      vaso = caixa(100, 50, 80, 20, 20, 40)
      vaso.name = 'Vaso alto'
      vaso.material = m.materials.add('cerâmica')
      sel(vaso)
      n_antes = m.entities.to_a.size
      r = ok!(run_kit('acervo', 'save', 'novo_nome' => '', 'categoria' => 'objetos', 'estilo' => 'minimalista'))
      assert_match(/Vaso alto/, r['msg'])
      assert_equal ['planê.mob · guardar no acervo', :desfeita], ultima_op, 'guardar não pode deixar nada no modelo'
      assert_equal n_antes, m.entities.to_a.size, 'sobrou cópia no modelo'
      assert m.selection.to_a.include?(vaso)
      it = r['acervo'].first
      assert_equal 1, r['acervo'].size
      assert_equal %w[Vaso\ alto objetos minimalista], [it['nome'], it['categoria'], it['estilo']]
      assert_equal [20.0, 20.0, 40.0], it['medidas']
      assert File.size?(File.join(dir, "#{it['id']}.skp")), 'o .skp não foi gravado'
      assert_equal File.join(dir, "#{it['id']}.png"), it['miniatura']
      assert_equal '', r['valores']['novo_nome'], 'o campo do nome limpa depois de guardar'
      # colocar: carrega uma vez e reaproveita
      r2 = ok!(run_kit('acervo', 'place', 'item' => it['id']))
      assert r2['clicando']
      ok!(run_kit('acervo', 'place', 'item' => it['id']))
      defs = m.definitions.select { |d| d.get_attribute('marce', 'acervo') == it['id'] }
      assert_equal 1, defs.size, 'o objeto devia ser carregado uma vez só'
      assert_equal 'Vaso alto (acervo)', defs[0].name
      ficha = ok!(run_kit('acervo', 'list'))['acervo'].first
      assert_equal 2, ficha['usos']
      refute_nil ficha['ultimo_uso']
      # tirar do acervo apaga os arquivos, mas o que já está no modelo continua
      r3 = ok!(run_kit('acervo', 'remove', 'item' => it['id']))
      assert_empty r3['acervo']
      refute File.exist?(File.join(dir, "#{it['id']}.skp"))
      assert defs[0].valid? if defs[0].respond_to?(:valid?)
      refute run_kit('acervo', 'place', 'item' => it['id'])['ok']
    end
  end

  def test_acervo_composicao_e_nome_sugerido
    com_pasta_acervo do
      a = caixa(0, 0, 0, 60, 60, 75)
      a.name = 'Mesa posta'
      b = caixa(100, 0, 0, 40, 40, 45)
      sel(a, b)
      r = ok!(run_kit('acervo', 'save', 'categoria' => 'nao_existe'))
      it = r['acervo'].first
      assert_equal 'Mesa posta', it['nome']
      assert_equal 'objetos', it['categoria'], 'categoria desconhecida vira objetos'
      assert_equal [140.0, 60.0, 75.0], it['medidas'], 'os dois juntos'
      # o nome de feltro também vai para o acervo
      ok!(run_kit('nome', 'build', 'texto' => 'Bia'))
      sel(grupos(/\ANome/))
      r2 = ok!(run_kit('acervo', 'save', 'categoria' => 'parede'))
      assert_equal 'Nome Bia', r2['acervo'].first['nome']
      assert_equal 2, r2['acervo'].size
    end
  end

  def test_acervo_sem_objeto_avisa
    com_pasta_acervo do
      r = run_kit('acervo', 'save', {})
      refute r['ok']
      assert_match(/Selecione o objeto/, r['msg'])
      f = m.entities.add_face(pt(0, 0, 0), pt(10, 0, 0), pt(10, 10, 0))
      sel(f)
      r = run_kit('acervo', 'save', {})
      refute r['ok']
      assert_match(/faça um grupo/, r['msg'])
      assert_empty ok!(run_kit('acervo', 'list'))['acervo']
    end
  end

  # ------------------------------------------------------------------ janela
  def test_erro_vira_mensagem
    r = run_kit('nada', 'build')
    refute r['ok']
    r2 = run_kit('ripado', 'acao_que_nao_existe')
    refute r2['ok']
  end
end
