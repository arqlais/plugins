# Testa as horas de cada projeto num SketchUp simulado (test/sim/su_sim.rb), com a pasta de
# configurações numa pasta temporária: nenhum arquivo de verdade é tocado.
# Uso: ruby test/horas_sim.rb   (o ruby_test.rb também roda este arquivo)
require 'json'
require 'tmpdir'
require 'fileutils'
require_relative 'sim/su_sim'
require 'minitest/autorun'

RAIZ_HORAS = File.expand_path('..', __dir__)
module ArqLais
  module Marce
    VERSAO = 'teste'.freeze unless const_defined?(:VERSAO, false)
    PASTA = File.join(RAIZ_HORAS, 'src', 'marce') unless const_defined?(:PASTA, false)
    PASTA_UI = File.join(PASTA, 'ui') unless const_defined?(:PASTA_UI, false)
    DICT = 'marce'.freeze unless const_defined?(:DICT, false)
    module Dialogo; end
  end
end
require File.join(RAIZ_HORAS, 'src', 'marce', 'util')
require File.join(RAIZ_HORAS, 'src', 'marce', 'detalhar')
require File.join(RAIZ_HORAS, 'src', 'marce', 'horas')

class TesteHorasSim < Minitest::Test
  H = ArqLais::Marce::Horas

  def m; Sketchup.active_model; end

  def setup
    Sketchup.reset_model!
    @cfg = Dir.mktmpdir('planemob-horas')
    ENV['APPDATA'] = @cfg
    Sketchup.write_default(H::PREF, 'ocioso', 300)
    $timers = []
    UI.answers = {}
    UI.log = []
    H.instance_variable_set(:@pendente, {})
    H.instance_variable_set(:@ultimo, nil)
    H.instance_variable_set(:@etapa, nil)
    H.instance_variable_set(:@agendado, false)
    H.instance_variable_set(:@nao_gravado, 0)
    %i[@agregado @trechos_pendentes @paradas_pendentes @trecho @aberto_gravado @resumos @resumo @dlg].each { |v| H.instance_variable_set(v, nil) }
    @proj = File.join(@cfg, 'Projetos', 'Apto 82', 'Marcenaria')
    FileUtils.mkdir_p(@proj)
  end

  def teardown
    FileUtils.rm_rf(@cfg)
  end

  def em(arquivo)
    m.path = File.join(@proj, arquivo)
  end

  # eventos de mexer no arquivo em t0 + cada segundo da lista
  def mexer(*segundos, t0: Time.local(2026, 12, 18, 9, 0, 0))
    segundos.each { |s| H.atividade(m, t0 + s) }
  end

  def rodar_timers
    while (t = $timers.shift)
      t.call
    end
  end

  def dados; H.ler['arquivos']; end

  def test_conta_o_tempo_entre_os_toques_e_pausa_quando_para
    em('M00 - Apto 82.skp')
    mexer(0, 30, 90, 150, 1000, 1020) # 150 s seguidos, parada de 14 min, mais 20 s
    H.gravar
    a = dados.values.first
    assert_equal 170, a['dias']['2026-12-18']['modelagem'].round
    assert_equal 'Apto 82', a['projeto'], 'a pasta Marcenaria conta como a do projeto'
    assert_equal 'M00 - Apto 82', a['nome']
  end

  def test_pausa_configuravel
    Sketchup.write_default(H::PREF, 'ocioso', 60)
    em('M00.skp')
    mexer(0, 50, 200, 230)
    H.gravar
    assert_equal 80, dados.values.first['dias']['2026-12-18']['modelagem'].round
  end

  def test_etapas
    em('M01 - Cozinha.skp')
    mexer(0, 100)
    em('M00 - Apto 82.skp')
    H.instance_variable_set(:@etapa, nil)
    g = m.entities.add_group
    g.set_attribute('marce', 'spec', '{}')
    m.selection.add(g)
    mexer(200, 260)
    m.selection.clear
    H.instance_variable_set(:@etapa, nil)
    mexer(400, 430)
    H.gravar
    m01 = dados.values.find { |a| a['nome'] == 'M01 - Cozinha' }
    m00 = dados.values.find { |a| a['nome'] == 'M00 - Apto 82' }
    assert_equal 100, m01['dias']['2026-12-18']['detalhamento'].round
    # 100→200 e 200→260 com o móvel selecionado; 260→400 e 400→430 sem seleção
    assert_equal 160, m00['dias']['2026-12-18']['marcenaria'].round
    assert_equal 170, m00['dias']['2026-12-18']['modelagem'].round
    assert_equal m01['pasta'], m00['pasta'], 'M00 e M01 somam no mesmo projeto'
  end

  def test_arquivo_sem_salvar_vai_para_o_projeto_quando_salva
    m.path = ''
    mexer(0, 120)
    H.gravar
    assert_empty dados, 'o tempo sem salvar espera'
    em('M00 - Novo.skp')
    H.salvo(m)
    rodar_timers
    assert_equal 120, dados.values.first['dias']['2026-12-18']['modelagem'].round
  end

  def test_grava_sozinho_a_cada_minuto_de_trabalho_e_soma_com_o_que_ja_tinha
    em('M00.skp')
    File.write(H.arquivo_dados, JSON.generate('arquivos' => { H.normaliza(m.path) => { 'pasta' => 'x', 'dias' => { '2026-12-18' => { 'modelagem' => 1000 } } } }))
    mexer(0, 40)
    assert_empty $timers, 'menos de 1 minuto: ainda não grava'
    mexer(80)
    refute_empty $timers
    rodar_timers
    assert_equal 1080, dados.values.first['dias']['2026-12-18']['modelagem'].round
    assert_equal 'Apto 82', dados.values.first['projeto']
  end

  def test_dias_separados
    em('M00.skp')
    mexer(0, 60, t0: Time.local(2026, 12, 17, 22, 0, 0))
    mexer(0, 90, t0: Time.local(2026, 12, 18, 9, 0, 0))
    H.gravar
    d = dados.values.first['dias']
    assert_equal [60, 90], [d['2026-12-17']['modelagem'].round, d['2026-12-18']['modelagem'].round]
    assert_equal '2026-12-18', dados.values.first['ultimo']
  end

  def test_apagar_projeto
    em('M00.skp')
    mexer(0, 60)
    other = File.join(@cfg, 'Outro', 'M00.skp')
    FileUtils.mkdir_p(File.dirname(other))
    m.path = other
    mexer(200, 260)
    H.gravar
    assert_equal 2, dados.size
    _n, pasta = H.projeto_de(File.join(@proj, 'M00.skp'))
    H.apagar(pasta, 'projeto')
    assert_equal ['Outro'], dados.values.map { |a| a['projeto'] }
  end

  def test_observadores_so_anotam_e_nao_mexem_no_modelo
    em('M00.skp')
    H.ligar(m)
    obs = m.active_view.instance_variable_get(:@observers)
    refute_empty obs
    n = m.entities.size
    obs.each { |o| o.onViewChanged(m.active_view) }
    assert_equal n, m.entities.size
    assert_empty m.instance_variable_get(:@ops), 'nenhuma operação no modelo'
  end

  def test_estado_para_a_janela
    em('M00 - Apto 82.skp')
    mexer(0, 60)
    e = H.estado
    assert_equal 'Apto 82', e['nome_projeto']
    assert_equal H.normaliza(m.path), e['atual']
    assert_equal 1, e['arquivos'].size
    assert_equal 300, e['ocioso']
    JSON.generate(e)
  end

  def test_mandar_para_a_plane_abre_o_site
    H.mandar_para_plane('dados' => 'abc_-')
    assert_equal [:openURL, 'https://useplane.com.br/#/horas-sketchup?d=abc_-'], UI.log.last
  end

  def test_trechos_paradas_cena_e_ambiente
    em('M00 - Apto 82.skp')
    pg = m.pages.add('Cozinha')
    m.pages.selected_page = pg
    mexer(0, 60, 120)          # 2 min na cena Cozinha
    H.instance_variable_set(:@etapa, nil)
    m.pages.selected_page = m.pages.add('Planta')
    mexer(180, 240)            # muda de cena: novo trecho
    mexer(1500, 1530)          # parada de 21 min (não conta) e mais 30 s
    H.gravar
    d = H.ler
    tr = d['trechos']['2026-12-18']
    t0 = Time.local(2026, 12, 18, 9, 0, 0).to_i
    assert_equal [[t0, t0 + 120, 'Cozinha'], [t0 + 120, t0 + 240, 'Planta'], [t0 + 1500, t0 + 1530, 'Planta']], tr.map { |x| [x[0], x[1], x[4]] }
    assert_equal [[t0 + 240, t0 + 1500]], d['paradas']['2026-12-18']
    a = d['arquivos'].values.first
    assert_equal 120, a['cenas']['Cozinha'].round
    assert_equal 150, a['cenas']['Planta'].round
  end

  def test_trecho_aberto_e_regravado_sem_duplicar
    em('M00.skp')
    mexer(0, 30)
    H.gravar
    mexer(60, 90)
    H.gravar
    tr = H.ler['trechos']['2026-12-18']
    assert_equal 1, tr.size
    assert_equal 90, tr[0][1] - tr[0][0]
    assert_equal 90, H.ler['arquivos'].values.first['dias']['2026-12-18']['modelagem'].round
  end

  def test_ambiente_e_o_movel_selecionado
    em('M00.skp')
    g = m.entities.add_group
    g.name = 'Armário pia'
    g.set_attribute('marce', 'spec', '{}')
    m.selection.add(g)
    mexer(0, 60)
    H.gravar
    d = H.ler
    assert_equal 'Armário pia', d['trechos']['2026-12-18'][0][5]
    assert_equal 'marcenaria', d['trechos']['2026-12-18'][0][3]
    assert_equal 60, d['arquivos'].values.first['ambientes']['Armário pia'].round
  end

  def test_prazos_e_estado
    em('M00 - Apto 82.skp')
    mexer(0, 60)
    _n, pasta = H.projeto_de(m.path)
    pz = { 'inicio' => '2026-12-18', 'entregas' => [{ 'sigla' => 'EP', 'nome' => 'Estudo preliminar', 'data' => '2027-01-15', 'tem' => true }] }
    assert H.salvar_prazos(pasta, pz)
    e = H.estado
    assert_equal pz, e['projetos'][pasta]
    assert e['trechos'].is_a?(Hash)
    assert_equal true, e['resumo_ao_abrir']
    H.apagar(pasta, 'projeto')
    assert_empty H.ler['projetos']
    assert_empty H.ler['trechos'].values.flatten
  end

  def test_resumo_ao_abrir_so_com_horas_e_uma_vez
    em('M00.skp')
    H.resumo_ao_abrir(m)
    rodar_timers
    assert_nil H.instance_variable_get(:@resumo), 'sem horas, sem resumo'
    H.instance_variable_set(:@resumos, nil)
    mexer(0, 90)
    H.gravar
    H.resumo_ao_abrir(m)
    rodar_timers
    refute_nil H.instance_variable_get(:@resumo)
    H.instance_variable_set(:@resumo, nil)
    H.resumo_ao_abrir(m)
    rodar_timers
    assert_nil H.instance_variable_get(:@resumo), 'uma vez por arquivo'
    Sketchup.write_default(H::PREF, 'resumo', false)
    H.instance_variable_set(:@resumos, nil)
    H.resumo_ao_abrir(m)
    rodar_timers
    assert_nil H.instance_variable_get(:@resumo), 'desligado nos ajustes'
  ensure
    Sketchup.write_default(H::PREF, 'resumo', true)
  end

  def test_planilha_sai_com_bom_e_ponto_e_virgula
    c = H.salvar_planilha('nome' => 'Apto 82', 'csv' => "data;minutos\n18/12/2026;1,5")
    b = File.binread(c)
    assert b.start_with?("\xEF\xBB\xBF".b)
    assert_includes b, "data;minutos\r\n18/12/2026;1,5"
  end
end

class TesteHorasJanelas < Minitest::Test
  H = ArqLais::Marce::Horas

  def setup
    Sketchup.reset_model!
    @cfg = Dir.mktmpdir('planemob-horas')
    ENV['APPDATA'] = @cfg
    $timers = []
    $js = []
    UI.log = []
    %i[@pendente @agregado @trechos_pendentes @paradas_pendentes @trecho @ultimo @etapa @dlg @resumo].each { |v| H.instance_variable_set(v, nil) }
    Sketchup.active_model.path = File.join(@cfg, 'Apto', 'M00.skp')
  end

  def teardown
    Sketchup.write_default(H::PREF, 'resumo', true)
    Sketchup.write_default(H::PREF, 'pessoa', '')
    FileUtils.rm_rf(@cfg)
  end

  def test_resumo_abre_a_janela_completa_e_fecha
    H.abrir_resumo
    r = H.instance_variable_get(:@resumo)
    r.call('pronto', '')
    assert_includes $js.last, '"modo":"resumo"'
    r.call('completo', '')
    $timers.shift.call while $timers.any?
    refute r.visible?
    assert H.instance_variable_get(:@dlg).visible?, 'abriu a janela das horas'
    assert_nil H.instance_variable_get(:@resumo)
  end

  def test_janela_salva_prazos_pessoa_e_ajustes
    H.abrir
    d = H.instance_variable_get(:@dlg)
    _n, pasta = H.projeto_de(Sketchup.active_model.path)
    d.call('prazos', JSON.generate('pasta' => pasta, 'dados' => { 'inicio' => '2026-12-18', 'entregas' => [] }))
    d.call('pessoa', JSON.generate('nome' => ' Laís '))
    d.call('resumo', JSON.generate('ligado' => false))
    assert_equal '2026-12-18', H.ler['projetos'][pasta]['inicio']
    assert_equal 'Laís', H.pessoa
    refute H.resumo_ao_abrir?
    assert_includes $js.last, '"pessoa":"Laís"'
  end
end
