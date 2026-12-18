# Testa o detalhamento (gerar M01/P01 e as cenas) num SketchUp simulado (test/sim/su_sim.rb),
# sempre em pastas temporárias criadas aqui: nenhum arquivo de verdade é tocado.
# Uso: ruby test/detalhar_sim.rb   (o ruby_test.rb também roda este arquivo)
require 'json'
require 'tmpdir'
require 'fileutils'
require_relative 'sim/su_sim'
require 'minitest/autorun'

RAIZ_DET = File.expand_path('..', __dir__)
module ArqLais
  module Marce
    VERSAO = 'teste'.freeze
    PASTA = File.join(RAIZ_DET, 'src', 'marce')
    PASTA_UI = File.join(PASTA, 'ui')
    DICT = 'marce'.freeze
  end
end
require File.join(RAIZ_DET, 'src', 'marce', 'util')
require File.join(RAIZ_DET, 'src', 'marce', 'detalhar')

module Sketchup
  def self.open_file(p) (@abertos ||= []) << p; true end
  def self.abertos; @abertos ||= []; end
end

class TesteDetalharSim < Minitest::Test
  D = ArqLais::Marce::Detalhar

  def m; Sketchup.active_model; end

  def caixa(nome, x = 0, larg = 60, prof = 55, alt = 80, spec: nil)
    g = m.entities.add_group
    f = g.entities.add_face([0, 0, 0], [larg.cm, 0, 0], [larg.cm, prof.cm, 0], [0, prof.cm, 0])
    f.reverse! if f.normal.z < 0
    f.pushpull(alt.cm)
    g.transformation = Geom::Transformation.translation([x.cm, 0, 0])
    g.name = nome
    g.set_attribute('marce', 'spec', JSON.generate(spec)) if spec
    g
  end

  def sel(*e) m.selection.clear; m.selection.add(e.flatten) end

  def setup
    Sketchup.reset_model!
    Sketchup.write_default(D::PREF, 'pendentes', '[]')
    UI.answers = {}
    UI.log = []
    $timers = []
    @raiz = Dir.mktmpdir('planemob-detalhar')
    @marc = File.join(@raiz, 'Cliente [2026]', 'Marcenaria')
    FileUtils.mkdir_p(@marc)
    m.path = File.join(@marc, 'M00 - Apto.skp')
    File.write(m.path, 'm00')
  end

  def teardown
    assert_equal 0, m.open_ops, 'ficou operação aberta (o Ctrl+Z não fecharia)'
    FileUtils.rm_rf(@raiz)
  end

  def skps(p = @marc) Dir.entries(p, encoding: 'UTF-8').select { |f| f =~ /\.skp\z/i }.sort end

  def test_gera_m01_m02_na_pasta_do_m00_e_renomeia
    a = caixa('Cozinha')
    b = caixa('', 100)
    b.definition.name = 'Painel TV'
    sel(a, b)
    r = D.gerar(m, 'tipo' => 'M')
    assert r['ok'], r['msg']
    assert_equal ['M00 - Apto.skp', 'M01 - Cozinha.skp', 'M02 - Painel TV.skp'], skps
    assert_equal 'M01 - Cozinha', a.name
    assert_equal 'M02 - Painel TV', b.name
    assert_equal 'M01', a.get_attribute(D::DICT_D, 'codigo')
    assert_equal 'M01 - Cozinha.skp', a.get_attribute(D::DICT_D, 'arquivo'), 'vínculo guarda só o nome, não o caminho'
    assert_equal [:ok], m.ops.map(&:last).uniq
    assert_equal 2, D.pendentes.size
    refute skps.any? { |f| f.include?('~planemob') }, 'sobrou arquivo temporário'
  end

  def test_proximo_numero_livre_continua_da_pasta
    File.write(File.join(@marc, 'M01 - Antigo.skp'), 'x')
    File.write(File.join(@marc, 'M04 - Outro.skp'), 'x')
    a = caixa('Banco')
    sel(a)
    assert D.gerar(m, 'tipo' => 'M')['ok']
    assert_includes skps, 'M05 - Banco.skp'
  end

  def test_movel_da_planemob_fica_com_o_codigo_do_projeto
    caixa('Cozinha', 0, spec: { 'codigo' => 'M01', 'nome' => 'Cozinha' })
    b = caixa('Painel', 100, spec: { 'codigo' => 'M03', 'nome' => 'Painel TV' })
    c = caixa('Banco solto', 200)
    sel(b, c)
    r = D.gerar(m, 'tipo' => 'M')
    assert r['ok'], r['msg']
    assert_includes skps, 'M03 - Painel TV.skp'
    # o bloco solto não pega M01 nem M03 (códigos de móveis da planê.mob do projeto)
    assert_includes skps, 'M02 - Banco solto.skp'
  end

  def test_codigo_ocupado_por_outro_arquivo_vai_para_o_proximo
    File.write(File.join(@marc, 'M03 - Outro movel.skp'), 'x')
    b = caixa('Painel', 0, spec: { 'codigo' => 'M03', 'nome' => 'Painel TV' })
    sel(b)
    assert D.gerar(m, 'tipo' => 'M')['ok']
    assert_includes skps, 'M04 - Painel TV.skp'
  end

  def test_gerar_de_novo_atualiza_o_mesmo_arquivo_ou_cria_novo
    a = caixa('Cozinha')
    sel(a)
    assert D.gerar(m, 'tipo' => 'M')['ok']
    est = D.estado(m, 'tipo' => 'M')
    assert est['tem_vinculo']
    assert_equal 'M01 - Cozinha.skp', est['itens'][0]['vinculo']
    assert est['itens'][0]['atualiza']
    r = D.gerar(m, 'tipo' => 'M', 'atualizar' => true)
    assert r['ok']
    assert r['arquivos'][0]['atualizado']
    assert_equal ['M00 - Apto.skp', 'M01 - Cozinha.skp'], skps
    refute Dir.entries(@marc).any? { |f| f.include?('planemob-antes') }, 'sobrou cópia de segurança'
    r = D.gerar(m, 'tipo' => 'M', 'atualizar' => false)
    assert r['ok']
    assert_equal ['M00 - Apto.skp', 'M01 - Cozinha.skp', 'M02 - Cozinha.skp'], skps
    assert_equal 'M02 - Cozinha', a.name
  end

  def test_atualizar_com_nome_novo_troca_o_nome_do_arquivo
    a = caixa('Cozinha')
    sel(a)
    D.gerar(m, 'tipo' => 'M')
    r = D.gerar(m, 'tipo' => 'M', 'atualizar' => true, 'nomes' => { a.persistent_id.to_s => 'Cozinha gourmet' })
    assert r['ok'], r['msg']
    assert_equal ['M00 - Apto.skp', 'M01 - Cozinha gourmet.skp'], skps
  end

  def test_vinculo_sobrevive_a_pasta_mudar_de_lugar
    a = caixa('Cozinha')
    sel(a)
    D.gerar(m, 'tipo' => 'M')
    nova = File.join(@raiz, 'outro pc', 'Marcenaria')
    FileUtils.mkdir_p(File.dirname(nova))
    FileUtils.mv(@marc, nova)
    @marc = nova
    m.path = File.join(nova, 'M00 - Apto.skp')
    assert_equal 'M01 - Cozinha.skp', D.estado(m, 'tipo' => 'M')['itens'][0]['vinculo']
  end

  def test_vinculo_do_gerador_antigo_continua
    File.write(File.join(@marc, 'M02 - Cozinha.skp'), 'x')
    a = caixa('M02 - Cozinha')
    a.set_attribute('lavi_marcenaria', 'arquivo', 'C:\\Outra\\Pasta\\M02 - Cozinha.skp')
    sel(a)
    it = D.estado(m, 'tipo' => 'M')['itens'][0]
    assert_equal 'M02', it['codigo']
    assert it['atualiza']
    assert_equal 'Cozinha', it['nome'], 'tira o "M02 - " antigo do nome'
  end

  def test_marmoraria_vai_para_a_pasta_marmoraria
    marm = File.join(File.dirname(@marc), 'Marmoraria')
    FileUtils.mkdir_p(marm)
    File.write(File.join(marm, 'P01 - Lavabo.skp'), 'x')
    a = caixa('Bancada em granito')
    sel(a)
    assert_equal 'P', D.estado(m)['tipo'], 'nome de pedra sugere marmoraria'
    r = D.gerar(m, 'tipo' => 'P')
    assert r['ok'], r['msg']
    assert_includes skps(marm), 'P02 - Bancada em granito.skp'
    assert_equal ['M00 - Apto.skp'], skps
  end

  def test_marmoraria_sem_pasta_fica_com_o_m00
    a = caixa('Bancada')
    sel(a)
    assert D.gerar(m, 'tipo' => 'P')['ok']
    assert_includes skps, 'P01 - Bancada.skp'
  end

  def test_sem_salvar_sem_selecao_e_limite
    sel(caixa('Cozinha'))
    m.path = ''
    refute D.gerar(m, 'tipo' => 'M')['ok']
    m.path = File.join(@marc, 'M00 - Apto.skp')
    m.selection.clear
    refute D.gerar(m, 'tipo' => 'M')['ok']
    sel((0..15).map { |i| caixa("Movel #{i}", i * 70) })
    r = D.gerar(m, 'tipo' => 'M')
    refute r['ok']
    assert_match(/máximo 15/, r['msg'])
    assert_equal ['M00 - Apto.skp'], skps
  end

  def test_erro_no_meio_desfaz_tudo_e_nao_deixa_arquivo
    a = caixa('Cozinha')
    b = caixa('Painel', 100)
    File.write(File.join(@marc, 'M01 - Cozinha.skp'), 'versao antiga')
    a.set_attribute(D::DICT_D, 'codigo', 'M01')
    a.set_attribute(D::DICT_D, 'arquivo', 'M01 - Cozinha.skp')
    a.set_attribute(D::DICT_D, 'tipo', 'M')
    b.definition.define_singleton_method(:save_as) { |_p| raise 'disco cheio' }
    sel(a, b)
    r = D.gerar(m, 'tipo' => 'M', 'atualizar' => true)
    refute r['ok']
    assert_match(/Nada mudou/, r['msg'])
    assert_equal [:desfeita], m.ops.map(&:last)
    assert_equal ['M00 - Apto.skp', 'M01 - Cozinha.skp'], skps
    assert_equal 'versao antiga', File.read(File.join(@marc, 'M01 - Cozinha.skp'))
    assert_equal 'Cozinha', a.name
    assert_equal 'Painel', b.name
  end

  def test_nomes_com_caracteres_proibidos_no_windows
    a = caixa('Armário 1/2: "suíte"?')
    sel(a)
    assert D.gerar(m, 'tipo' => 'M')['ok']
    assert_includes skps, 'M01 - Armário 12 suíte.skp'
  end

  def test_abrir_salva_o_m00_e_abre_depois
    sel(caixa('Cozinha'))
    D.gerar(m, 'tipo' => 'M')
    r = D.abrir_gerado(m, 0)
    assert r['ok'], r['msg']
    assert_empty Sketchup.abertos.select { |p| p.include?('M01') }, 'não abre no meio do clique'
    $timers.each(&:call)
    assert_equal File.join(@marc, 'M01 - Cozinha.skp'), Sketchup.abertos.last
  end

  # ---------------------------------------------------------------- cenas

  def test_sete_cenas_paralelas_com_dois_cortes
    caixa('Cozinha', 0, 240, 60, 90)
    r = D.criar_cenas(m)
    assert r['ok'], r['msg']
    nomes = m.pages.map(&:name)
    assert_equal ['01 Vista frontal', '02 Vista lateral esquerda', '03 Vista lateral direita', '04 Vista superior',
                  '05 Corte lateral esquerdo', '06 Corte frontal', '07 Isométrica'], nomes
    assert m.pages.all? { |p| !p.camera.perspective? }, 'todas paralelas'
    cortes = m.entities.grep(Sketchup::SectionPlane)
    assert_equal 2, cortes.size
    lat = m.pages['05 Corte lateral esquerdo']
    vista = m.pages['02 Vista lateral esquerda']
    assert lat.section_on, 'o corte lateral fica ativo na cena dele'
    assert_nil vista.section_on
    # o corte lateral esquerdo olha para o mesmo lado da vista lateral esquerda
    assert_in_delta 1.0, lat.camera.direction.dot(vista.camera.direction), 1e-6
    # e a normal do plano é o sentido do olhar (a metade entre a câmera e o plano some)
    a, b, c, = lat.section_on.get_plane
    assert_in_delta 1.0, Geom::Vector3d.new(a, b, c).dot(lat.camera.direction), 1e-6
    assert_nil m.pages['01 Vista frontal'].section_on
    assert_equal false, m.rendering_options['DisplaySectionPlanes']
    assert_equal m.pages['01 Vista frontal'], m.pages.selected_page
  end

  def test_refazer_cenas_nao_duplica_e_mantem_as_suas
    caixa('Cozinha')
    m.pages.add('Minha cena')
    D.criar_cenas(m)
    D.criar_cenas(m)
    assert_equal 8, m.pages.size
    assert_equal 2, m.entities.grep(Sketchup::SectionPlane).size
    assert m.pages['Minha cena']
  end

  def test_cena_com_nome_igual_ao_seu_nao_quebra
    caixa('Cozinha')
    m.pages.add('01 Vista frontal')
    assert D.criar_cenas(m)['ok']
    assert m.pages['01 Vista frontal (planê.mob)']
  end

  def test_inverter_cortes
    caixa('Cozinha')
    refute D.inverter_cortes(m)['ok']
    D.criar_cenas(m)
    antes = D.cortes(m).map(&:get_plane)
    assert D.inverter_cortes(m)['ok']
    depois = D.cortes(m).map(&:get_plane)
    antes.zip(depois).each { |p, q| p.zip(q).each { |x, y| assert_in_delta(-x, y, 1e-9) } }
  end

  def test_arquivo_vazio_nao_cria_cena
    refute D.criar_cenas(m)['ok']
    assert_equal 0, m.pages.size
  end

  def test_cenas_sozinhas_so_no_arquivo_gerado
    sel(caixa('Cozinha'))
    D.gerar(m, 'tipo' => 'M')
    # abre outro arquivo qualquer: nada acontece
    outro = Sketchup.reset_model!
    outro.path = File.join(@marc, 'Cliente - nao mexer.skp')
    caixa('Sofá')
    $timers = []
    D.ao_abrir(outro)
    $timers.each(&:call)
    assert_equal 0, outro.pages.size
    # abre o M01 gerado: cria as 7 cenas uma vez só
    m01 = Sketchup.reset_model!
    m01.path = File.join(@marc, 'M01 - Cozinha.skp')
    caixa('Cozinha')
    $timers = []
    D.ao_abrir(m01)
    $timers.each(&:call)
    assert_equal 7, m01.pages.size
    assert_empty D.pendentes
    $timers = []
    D.ao_abrir(m01)
    $timers.each(&:call)
    assert_equal 7, m01.pages.size
  end

  def test_estado_para_a_janela
    a = caixa('Cozinha', 0, spec: { 'codigo' => 'M02', 'nome' => 'Cozinha' })
    sel(a)
    e = D.estado(m, 'tipo' => 'M')
    assert e['salvo']
    assert_equal 1, e['qtd']
    assert_equal 'M02', e['itens'][0]['codigo']
    assert e['itens'][0]['planemob']
    assert e['itens'][0]['mesmo_codigo']
    assert_equal @marc, e['pasta']
    JSON.generate(e)
  end
end
