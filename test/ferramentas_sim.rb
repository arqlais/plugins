# Testa as ferramentas (kit/: ripado, forro, revestimento, copiar em grade, faces e peso) num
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

  # ------------------------------------------------------------------ janela
  def test_erro_vira_mensagem
    r = run_kit('nada', 'build')
    refute r['ok']
    r2 = run_kit('ripado', 'acao_que_nao_existe')
    refute r2['ok']
  end
end
