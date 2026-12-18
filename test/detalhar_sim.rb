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
require File.join(RAIZ_DET, 'src', 'marce', 'autoteste')

module Sketchup
  def self.open_file(p) (@abertos ||= []) << p; true end
  def self.abertos; @abertos ||= []; end
end

class TesteDetalharSim < Minitest::Test
  D = ArqLais::Marce::Detalhar

  def m; Sketchup.active_model; end

  def caixa(nome, x = 0, larg = 60, prof = 55, alt = 80, spec: nil, y: 0, z: 0, ents: nil)
    g = (ents || m.entities).add_group
    f = g.entities.add_face([0, 0, 0], [larg.cm, 0, 0], [larg.cm, prof.cm, 0], [0, prof.cm, 0])
    f.reverse! if f.normal.z < 0
    f.pushpull(alt.cm)
    g.transformation = Geom::Transformation.translation([x.cm, y.cm, z.cm])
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
    ENV['APPDATA'] = File.join(@raiz, 'appdata') # a lista de pendentes fica num .json aqui
    FileUtils.mkdir_p(ENV['APPDATA'])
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
    assert_equal 2, m.entities.grep(Sketchup::Group).size, 'sobrou o envoltório temporário no M00'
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
    original = D.method(:salvar_com_movel)
    D.define_singleton_method(:salvar_com_movel) { |mod, inst, dest, nome| inst == b ? raise('disco cheio') : original.call(mod, inst, dest, nome) }
    sel(a, b)
    r = D.gerar(m, 'tipo' => 'M', 'atualizar' => true)
    refute r['ok']
    D.define_singleton_method(:salvar_com_movel, original)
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

  # armário (em cm): laterais/divisórias de 1,8 cm em pé, base, tampo e fundo, num grupo só como no M01
  def armario(x0, larg, mods, prof = 55, alt = 70, y0: 0)
    mov = m.entities.add_group
    w = larg.to_f / mods
    (0..mods).each { |i| caixa("Lateral #{i}", x0 + i * w - 0.9, 1.8, prof, alt, y: y0, ents: mov.entities) }
    caixa('Base', x0, larg, prof, 1.8, y: y0, ents: mov.entities)
    caixa('Tampo', x0, larg, prof, 1.8, y: y0, z: alt - 1.8, ents: mov.entities)
    caixa('Fundo', x0, larg, 0.6, alt, y: y0 + prof - 0.6, ents: mov.entities)
    mov
  end

  def nomes; m.pages.map(&:name); end

  def test_movel_reto_um_corte_lateral_por_modulo
    armario(0, 180, 3)
    r = D.criar_cenas(m)
    assert r['ok'], r['msg']
    assert_equal ['01 Vista frontal', '02 Vista lateral esquerda', '03 Vista lateral direita', '04 Vista superior',
                  '05 Corte lateral A · módulo 1 · 60 cm', '06 Corte lateral B · módulo 2 · 60 cm', '07 Corte lateral C · módulo 3 · 60 cm',
                  '08 Corte frontal D', '09 Isométrica'], nomes
    assert m.pages.all? { |p| !p.camera.perspective? }, 'todas paralelas'
    assert_equal 4, D.cortes(m).size
    # cada corte lateral passa no meio do módulo dele
    xs = %w[A B C].map { |l| m.pages.find { |p| p.name.include?("lateral #{l}") }.section_on }.map { |sp| a, _b, _c, d = sp.get_plane; (-d / a).to_mm.round }
    assert_equal [300, 900, 1500], xs
    vista = m.pages['02 Vista lateral esquerda']
    lat = m.pages.find { |p| p.name.include?('lateral A') }
    assert_nil vista.section_on
    # o corte lateral olha para o mesmo lado da vista lateral esquerda, e a normal é o sentido do olhar
    assert_in_delta 1.0, lat.camera.direction.dot(vista.camera.direction), 1e-6
    a, b, c, = lat.section_on.get_plane
    assert_in_delta 1.0, Geom::Vector3d.new(a, b, c).dot(lat.camera.direction), 1e-6
    assert_equal false, m.rendering_options['DisplaySectionPlanes']
    assert_equal m.pages['01 Vista frontal'], m.pages.selected_page
  end

  def test_movel_curto_o_corte_passa_no_meio_dele
    armario(300, 35, 1)
    D.criar_cenas(m)
    sp = m.pages.find { |p| p.name.include?('lateral A') }.section_on
    a, _b, _c, d = sp.get_plane
    assert_in_delta 3175, (-d / a).to_mm, 1, 'no meio dos 35 cm do móvel, não no meio do arquivo'
  end

  def test_movel_em_l_tem_vista_e_cortes_de_cada_braco
    armario(0, 240, 4, 60, 70, y0: 120)          # corrida no fundo
    perna = m.entities.add_group                   # perna à direita, frente virada para dentro do L
    (0..2).each { |i| caixa("Lateral perna #{i}", 180, 60, 1.8, 70, y: i * 60 - 0.9, ents: perna.entities) }
    caixa('Base perna', 180, 60, 120, 1.8, ents: perna.entities)
    caixa('Fundo perna', 239.4, 0.6, 120, 70, ents: perna.entities)
    r = D.criar_cenas(m)
    assert r['ok'], r['msg']
    assert_match(/em L/, r['msg'])
    n = nomes
    assert_includes n, '01 Vista frontal · braço 1'
    assert_includes n, '02 Vista frontal · braço 2'
    refute n.any? { |x| x.include?('lateral esquerda') }, 'a lateral esquerda seria a mesma câmera da frontal do braço 2'
    assert_equal 2, n.count { |x| x.include?('braço 2 · módulo') }
    assert n.any? { |x| x =~ /Corte frontal . · braço 2/ }
    f2 = m.pages['02 Vista frontal · braço 2']
    assert_in_delta 1.0, f2.camera.direction.dot(Geom::Vector3d.new(1, 0, 0)), 1e-6, 'olha a frente da perna, de dentro do L'
  end

  def test_frente_dos_dois_lados
    armario(0, 120, 2)
    pl = D.plano_movel(m)
    r = D.criar_cenas(m, ajuste: { 'caixa' => pl['caixa'], 'dois_lados' => true, 'cortes' => pl['cortes'] })
    assert r['ok'], r['msg']
    assert_includes nomes, '04 Vista posterior'
    assert nomes.any? { |x| x.include?('(de trás)') }
  end

  def test_ajuste_fica_guardado_no_arquivo
    armario(0, 180, 3)
    pl = D.plano_movel(m)
    cortes = pl['cortes'].map(&:dup)
    cortes[1]['ativo'] = false
    cortes[0]['pos'] = 100
    cortes << { 'id' => 'x1', 'tipo' => 'lateral', 'braco' => 0, 'pos' => 1700, 'ativo' => true, 'rotulo' => 'corte a mais' }
    assert D.criar_cenas(m, ajuste: { 'caixa' => pl['caixa'], 'cortes' => cortes })['ok']
    assert_equal 3, nomes.count { |x| x.include?('Corte lateral') }
    # criar de novo sem ajuste usa o que ficou guardado
    D.criar_cenas(m)
    assert_equal 3, nomes.count { |x| x.include?('Corte lateral') }
    assert_equal 100, D.plano_movel(m)['cortes'][0]['pos'].round
    # voltar ao automático
    assert_equal 4, D.plano_movel(m, {})['cortes'].count { |c| c['ativo'] }
  end

  def test_refazer_cenas_nao_duplica_e_mantem_as_suas
    armario(0, 120, 2)
    m.pages.add('Minha cena')
    D.criar_cenas(m)
    n = m.pages.size
    D.criar_cenas(m)
    assert_equal n, m.pages.size
    assert_equal 3, D.cortes(m).size
    assert m.pages['Minha cena']
  end

  def test_cena_com_nome_igual_ao_seu_nao_quebra
    armario(0, 60, 1)
    m.pages.add('01 Vista frontal')
    assert D.criar_cenas(m)['ok']
    assert m.pages['01 Vista frontal (planê.mob)']
  end

  def test_inverter_cortes_e_os_proximos_saem_do_mesmo_lado
    armario(0, 60, 1)
    refute D.inverter_cortes(m)['ok']
    D.criar_cenas(m)
    antes = D.cortes(m).map(&:get_plane)
    assert D.inverter_cortes(m)['ok']
    depois = D.cortes(m).map(&:get_plane)
    antes.zip(depois).each { |p, q| p.zip(q).each { |x, y| assert_in_delta(-x, y, 1e-9) } }
    D.criar_cenas(m)
    D.cortes(m).map(&:get_plane).zip(depois).each { |p, q| p.zip(q).each { |x, y| assert_in_delta(y, x, 1e-6) } }
  ensure
    Sketchup.write_default(D::PREF, 'cortes_invertidos', false)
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
    armario(0, 60, 1)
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

  def test_janela_mostra_o_plano_so_no_arquivo_do_movel
    armario(0, 120, 2)
    assert_nil D.estado(m)['plano'], 'no M00 não analisa a casa toda'
    m.path = File.join(@marc, 'M01 - Cozinha.skp')
    e = D.estado(m)
    assert_equal 'reto', e['plano']['forma']
    assert_equal 3, e['plano']['cortes'].size
    JSON.generate(e)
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

  def test_corte_frontal_nao_cai_dentro_de_chapa
    dp = ArqLais::Marce::DetalharPlano
    # fundo duplo no meio da ilha (447 a 453): o corte do meio (450) vai para o vão mais perto
    assert_in_delta 223.5, dp.desviar(450, [[447, 453]], 0, 900), 0.1
    # fora de chapa, fica onde está
    assert_equal 300, dp.desviar(300, [[447, 453]], 0, 900)
    assert_equal 450, dp.desviar(450, [], 0, 900)
  end

  # autoteste do detalhamento: a "imagem" é decidida pelo lado do corte em relação à câmera
  # (normal no sentido do olhar = o lado de dentro aparece; ao contrário = a peça de fora aparece)
  def autoteste_det(lado_certo)
    a = ArqLais::Marce::Autoteste
    a.singleton_class.send(:alias_method, :fracao_cor_real, :fracao_cor) unless a.respond_to?(:fracao_cor_real)
    a.define_singleton_method(:fracao_cor) do |view, _arq, _cor|
      sp = Sketchup.active_model.entities.active_section_plane
      x, y, z, = sp.get_plane
      dentro = Geom::Vector3d.new(x, y, z).dot(view.camera.direction) > 0
      dentro == lado_certo ? 0.0 : 0.3
    end
    a.testar_detalhamento
  ensure
    a.singleton_class.send(:alias_method, :fracao_cor, :fracao_cor_real)
  end

  def test_autoteste_do_detalhamento_confere_o_lado_do_corte
    r = autoteste_det(true)
    falhas = r['itens'].reject { |i| i['ok'] }
    assert_empty falhas, falhas.inspect
    nomes = r['itens'].map { |i| i['nome'] }
    assert_includes nomes, 'corte frontal mostra o lado de dentro'
    assert_includes nomes, 'corte lateral mostra o lado de dentro'
    assert_includes nomes, 'lado padrão dos cortes da planê.mob'
    assert_includes nomes, 'cotas no móvel (largura, módulos, altura e profundidade)'
    assert_includes nomes, 'cada cena mostra só as cotas dela'
    assert_includes nomes, 'cotas internas nos cortes (vão livre)'
    assert_empty D.tags_cotas(m), 'as etiquetas das cotas também saem'
    assert_equal 0, m.open_ops
    assert_equal 0, m.entities.size, 'o arquivo volta vazio'
    assert_equal 0, m.pages.size
    assert_nil m.materials['planê.mob autoteste frente']
    assert_nil m.get_attribute(D::DICT_D, 'plano')
    assert(m.instance_variable_get(:@ops).any? { |n, st| n.include?('autoteste do detalhamento') && st == :desfeita })
  end

  def test_autoteste_do_detalhamento_acusa_corte_do_lado_errado
    r = autoteste_det(false)
    lado = r['itens'].find { |i| i['nome'] == 'corte frontal mostra o lado de dentro' }
    refute lado['ok']
    assert_match(/inverter cortes/, lado['detalhe'])
    refute r['itens'].find { |i| i['nome'] == 'lado padrão dos cortes da planê.mob' }['ok']
  end

  # imagem inconclusiva (as duas fotos com a cor) não pode virar "padrão ao contrário"
  def test_autoteste_inconclusivo_nao_acusa_lado_padrao
    a = ArqLais::Marce::Autoteste
    a.singleton_class.send(:alias_method, :fracao_cor_real, :fracao_cor) unless a.respond_to?(:fracao_cor_real)
    a.define_singleton_method(:fracao_cor) do |view, _arq, cor|
      sp = Sketchup.active_model.entities.active_section_plane
      x, y, z, = sp.get_plane
      dentro = Geom::Vector3d.new(x, y, z).dot(view.camera.direction) > 0
      next(dentro ? 0.664 : 0.944) if cor == a::COR_LATERAL
      dentro ? 0.0 : 0.67
    end
    m.rendering_options['DrawHorizon'] = true
    m.rendering_options['DrawGround'] = true
    r = a.testar_detalhamento
    lat = r['itens'].find { |i| i['nome'] == 'corte lateral mostra o lado de dentro' }
    refute lat['ok']
    assert_match(/inconclusiva/, lat['detalhe'])
    pad = r['itens'].find { |i| i['nome'] == 'lado padrão dos cortes da planê.mob' }
    assert pad['ok'], pad.inspect
    ro = m.rendering_options
    assert_equal true, ro['DrawHorizon'], 'o céu volta como estava'
    assert_equal true, ro['DrawGround'], 'o chão volta como estava'
  ensure
    a.singleton_class.send(:alias_method, :fracao_cor, :fracao_cor_real)
  end

  def test_autoteste_do_detalhamento_nao_roda_no_projeto
    caixa('Balcão')
    r = ArqLais::Marce::Autoteste.testar_detalhamento
    assert_equal 1, r['itens'].size
    refute r['itens'][0]['ok']
    assert_match(/Arquivo › Novo/, r['itens'][0]['detalhe'])
    assert_equal 1, m.entities.size
    assert_empty m.instance_variable_get(:@ops)
  end

  def test_cor_do_teste_reconhecida_com_luz_e_sombra
    a = ArqLais::Marce::Autoteste
    mag = a::COR_FRENTE
    cia = a::COR_LATERAL
    cor = ->(r, g, b) { Sketchup::Color.new(r, g, b) }
    assert a.parecida?(cor.call(235, 40, 235), mag)
    assert a.parecida?(cor.call(110, 20, 118), mag), 'porta na sombra'
    refute a.parecida?(cor.call(200, 200, 200), mag), 'chapa cinza'
    refute a.parecida?(cor.call(196, 138, 149), mag), 'rosé do estilo'
    refute a.parecida?(cor.call(0, 0, 0), mag), 'preenchimento do corte'
    assert a.parecida?(cor.call(240, 200, 20), cia)
    assert a.parecida?(cor.call(120, 100, 10), cia), 'lateral na sombra'
    refute a.parecida?(cor.call(235, 40, 235), cia)
    # o céu do estilo padrão do SketchUp 2027 (medido na tela da Laís) não pode contar como a peça
    [[88, 190, 230], [78, 185, 227], [133, 207, 236], [192, 229, 247], [190, 191, 196]].each do |c|
      refute a.parecida?(cor.call(*c), cia), "céu/chão #{c.inspect}"
      refute a.parecida?(cor.call(*c), mag), "céu/chão #{c.inspect}"
    end
  end

  # ------------------------------------------------------------ cotas do móvel (1.48.0)
  C = ArqLais::Marce::CotasPlano

  def cotas; D.cotas_feitas(m); end
  def do_tipo(t, vista = nil) cotas.select { |d| d.get_attribute(D::DICT_D, 'cota') == t && (vista.nil? || d.layer.get_attribute(D::DICT_D, 'cotas') == vista) } end
  def medidas(t, vista = nil) do_tipo(t, vista).map { |d| d.length.to_mm.round }.sort end
  def peca(nome, x, y, z, l, p, a, ents)
    g = caixa(nome, x, l, p, a, y: y, z: z, ents: ents)
    g.set_attribute('marce', 'peca', nome)
    g
  end

  def test_cotas_do_movel_reto_em_cada_vista
    armario(0, 180, 3)
    r = D.criar_cenas(m)
    assert r['ok'], r['msg']
    assert_match(/cotas no móvel/, r['msg'])
    assert_equal [1818], medidas('largura', 'frontal'), 'as laterais de teste passam 9 mm de cada lado'
    assert_equal [600, 600, 600], medidas('modulo', 'frontal')
    assert_equal [700], medidas('altura', 'frontal'), 'móvel no piso: só a altura'
    assert_equal [550], medidas('profundidade', 'lateral_esq')
    assert_equal [550], medidas('profundidade', 'lateral_dir')
    assert_empty C.sobrepostas(cotas.map { |d| { 'vista' => d.layer.get_attribute(D::DICT_D, 'cotas'), 'a' => d.start[1].to_a.map(&:to_mm), 'b' => d.end[1].to_a.map(&:to_mm), 'off' => d.offset_vector.to_a.map(&:to_mm) } })
    # a cota da largura fica embaixo, mais longe que a dos módulos (nada sobreposto)
    assert do_tipo('largura').first.offset_vector.z < do_tipo('modulo').first.offset_vector.z
    # cada cena mostra só as cotas dela
    tags = D.tags_cotas(m).map { |l| [l.get_attribute(D::DICT_D, 'cotas'), l.name] }.to_h
    assert_equal 'planê.mob · cotas vista frontal', tags['frontal']
    frente = m.pages['01 Vista frontal']
    assert_equal true, frente.layers_state[tags['frontal']]
    assert_equal false, frente.layers_state[tags['lateral_esq']]
    assert_equal true, m.pages['02 Vista lateral esquerda'].layers_state[tags['lateral_esq']]
    iso = m.pages.find { |p| p.name.include?('Isométrica') }
    assert tags.values.all? { |n| iso.layers_state[n] == false }, 'a isométrica fica sem cotas'
    corte = m.pages.find { |p| p.name.include?('Corte lateral A') }
    assert_equal true, corte.layers_state['planê.mob · cotas corte A'], 'o corte mostra as cotas dele'
    assert tags.reject { |k, _| k == 'corte_A' }.values.all? { |n| corte.layers_state[n] == false }, 'e só as dele'
    assert frente.use_hidden_layers
  end

  def test_cada_gaveta_cotada_do_lado_do_gaveteiro
    mov = armario(0, 180, 3)
    # gaveteiro no módulo da direita: 3 frentes de 22,8 cm com 3 mm entre elas
    3.times { |i| peca('Frente gaveta', 120.2, -1.8, i * 23.1, 59.6, 1.8, 22.8, mov.entities) }
    # uma gaveta no módulo da esquerda, mais alta
    peca('Frente gaveta', 0.2, -1.8, 40, 59.6, 1.8, 30, mov.entities)
    peca('Frente gaveta interna', 60.2, 5, 10, 59.6, 1.8, 15, mov.entities)
    D.criar_cenas(m)
    g = do_tipo('gaveta', 'frontal')
    assert_equal [228, 228, 228, 300], g.map { |d| d.length.to_mm.round }.sort
    dir = g.select { |d| d.offset_vector.x > 0 }
    esq = g.select { |d| d.offset_vector.x < 0 }
    assert_equal 3, dir.size, 'as do gaveteiro da direita ficam à direita'
    assert_equal 1, esq.size
    # do lado direito, as gavetas ficam por fora da cota da altura
    alt = do_tipo('altura', 'frontal').first
    assert dir.all? { |d| d.offset_vector.x > alt.offset_vector.x }
    assert dir.all? { |d| (d.start[1].x.to_mm - 1809).abs < 1 }, 'medida na beira do móvel'
  end

  def test_bancada_e_aereo_no_mesmo_arquivo
    mov = m.entities.add_group
    # balcão de 60 cm de fundo até 90 cm; aéreo de 35 cm encostado na parede, de 150 a 220 cm
    caixa('Lateral', 0, 1.8, 60, 90, ents: mov.entities)
    caixa('Lateral', 118.2, 1.8, 60, 90, ents: mov.entities)
    caixa('Tampo', 0, 120, 60, 2, z: 88, ents: mov.entities)
    aereo = m.entities.add_group
    caixa('Lateral', 0, 1.8, 35, 70, y: 25, z: 150, ents: aereo.entities)
    caixa('Lateral', 118.2, 1.8, 35, 70, y: 25, z: 150, ents: aereo.entities)
    caixa('Base', 0, 120, 35, 1.8, y: 25, z: 150, ents: aereo.entities)
    r = D.criar_cenas(m)
    assert r['ok'], r['msg']
    assert_equal [600], medidas('bancada_aereo', 'frontal'), 'distância bancada → aéreo'
    assert_equal [700, 900], medidas('altura', 'frontal')
    assert_equal [2200], medidas('altura_total', 'frontal')
    assert_equal [600], medidas('profundidade', 'lateral_esq')
    assert_equal [350], medidas('profundidade_aereo', 'lateral_esq')
    # o corte frontal passa no balcão e no aéreo (entre 25 e 60 cm de fundo)
    pos = D.plano_movel(m)['cortes'].find { |c| c['tipo'] == 'frontal' }['pos']
    assert pos > 250 && pos < 600, "corte frontal em #{pos} mm não pega o aéreo"
  end

  def test_movel_suspenso_cota_do_piso
    mov = m.entities.add_group
    caixa('Lateral', 0, 1.8, 35, 70, z: 150, ents: mov.entities)
    caixa('Lateral', 78.2, 1.8, 35, 70, z: 150, ents: mov.entities)
    D.criar_cenas(m)
    assert_equal [1500], medidas('piso', 'frontal')
    assert_equal [700], medidas('altura', 'frontal')
  end

  def test_ripas_alternadas_em_cima_e_embaixo
    mov = armario(0, 60, 1)
    9.times { |i| peca('Ripa', 3 + i * 6, -3.8, 0, 3, 2, 70, mov.entities) }
    D.criar_cenas(m)
    r = do_tipo('ripa', 'frontal')
    assert_equal 9, r.size
    assert(r.all? { |d| (d.length.to_mm - 30).abs < 1 })
    cima = r.select { |d| d.offset_vector.z > 0 }
    baixo = r.select { |d| d.offset_vector.z < 0 }
    assert_equal [5, 4], [cima.size, baixo.size], 'uma em cima, outra embaixo'
    xs = r.sort_by { |d| d.start[1].x }.map { |d| d.offset_vector.z > 0 }
    assert_equal [true, false, true, false, true, false, true, false, true], xs
    assert_equal [30], medidas('vao_ripa', 'frontal')
    # embaixo, as ripas ficam mais perto do móvel que os módulos e a largura
    larg = do_tipo('largura').first
    assert baixo.all? { |d| d.start[1].z + d.offset_vector.z > larg.start[1].z + larg.offset_vector.z }
  end

  def test_movel_em_l_cotas_de_cada_braco
    armario(0, 240, 4, 60, 70, y0: 120)
    perna = m.entities.add_group
    (0..2).each { |i| caixa("Lateral perna #{i}", 180, 60, 1.8, 70, y: i * 60 - 0.9, ents: perna.entities) }
    caixa('Base perna', 180, 60, 120, 1.8, ents: perna.entities)
    D.criar_cenas(m)
    tags = D.tags_cotas(m).map { |l| l.get_attribute(D::DICT_D, 'cotas') }
    assert_includes tags, 'frontal0'
    assert_includes tags, 'frontal1'
    f2 = m.pages['02 Vista frontal · braço 2']
    nome2 = D.nome_tag_cotas('frontal1')
    assert_equal 'planê.mob · cotas vista frontal · braço 2', nome2
    assert_equal true, f2.layers_state[nome2]
    assert_equal false, f2.layers_state[D.nome_tag_cotas('frontal0')]
  end

  def test_refazer_cotas_nao_duplica_e_vale_para_cenas_antigas
    armario(0, 120, 2)
    D.criar_cenas(m)
    n = cotas.size
    assert n.positive?
    # cena feita por uma versão antiga (sem a chave das cotas)
    m.pages['01 Vista frontal'].delete_attribute(D::DICT_D, 'cotas')
    r = D.cotar(m)
    assert r['ok'], r['msg']
    assert_equal n, cotas.size
    assert_equal true, m.pages['01 Vista frontal'].layers_state[D.nome_tag_cotas('frontal')]
    # um ctrl+z desfaz tudo de uma vez
    assert_equal 0, m.open_ops
  end

  def test_cotar_arquivo_vazio_avisa
    r = D.cotar(m)
    refute r['ok']
  end

  def test_cotas_internas_nos_cortes
    mov = armario(0, 180, 3)
    # duas prateleiras rasas (50 cm) no módulo 1
    [30, 50].each { |z| caixa('Prateleira', 0.9, 58.2, 50, 1.8, z: z, ents: mov.entities) }
    D.criar_cenas(m)
    assert_equal [164, 182, 282], medidas('vao', 'corte_A'), 'vão livre entre as prateleiras do módulo 1'
    assert_equal [550], medidas('profundidade', 'corte_A')
    assert_equal [500], medidas('profundidade_prateleira', 'corte_A')
    assert_equal [664], medidas('vao', 'corte_B'), 'módulo 2 sem prateleira: base até o tampo'
    fr = D.tags_cotas(m).map { |l| l.get_attribute(D::DICT_D, 'cotas') }.find { |k| k == 'corte_D' }
    assert fr, 'corte frontal com cotas'
    assert_equal [582, 582, 582], medidas('vao_modulo', 'corte_D')
    assert_equal [164, 182, 282, 664, 664], medidas('vao', 'corte_D')
    assert_equal [1818], medidas('largura', 'corte_D')
    # as cotas ficam no plano do corte, do lado da câmera
    pg = m.pages.find { |p| p.name.include?('Corte frontal D') }
    a, b, c, d = pg.section_on.get_plane
    do_tipo('vao', 'corte_D').each do |dm|
      lado = dm.start[1].x * a + dm.start[1].y * b + dm.start[1].z * c + d
      assert lado.abs < 5.mm, 'perto do plano do corte'
      assert dm.start[1].y.to_mm < (-d / b).to_mm, 'entre a câmera e o corte'
    end
    lista = cotas.map { |dm| { 'vista' => dm.layer.get_attribute(D::DICT_D, 'cotas'), 'a' => dm.start[1].to_a.map(&:to_mm), 'b' => dm.end[1].to_a.map(&:to_mm), 'off' => dm.offset_vector.to_a.map(&:to_mm) } }
    assert_empty C.sobrepostas(lista)
  end

  def test_corte_sem_prateleira_de_gaveta
    mov = armario(0, 60, 1)
    caixa('Fundo da gaveta', 2, 50, 45, 1.2, z: 20, ents: mov.entities)
    D.criar_cenas(m)
    assert_equal [664], medidas('vao', 'corte_A'), 'o fundo da gaveta não é prateleira'
  end

  # ------------------------------------------------------------ pranchas no LayOut (1.50.0)
  P = ArqLais::Marce::PranchasLayout

  # LayOut de mentira: guarda o que a planê.mob pediu
  module ::Layout
    class Bounds; end
    class PageInfo; attr_accessor :width, :height, :top_margin, :bottom_margin, :left_margin, :right_margin; end
    class Page; attr_accessor :name; end
    class Pages
      include Enumerable
      def initialize; @l = [Page.new]; end
      def first; @l.first; end
      def [](i) @l[i] end
      def add(_n = nil) @l << Page.new; @l.last end
      def each(&b) @l.each(&b) end
      def size; @l.size; end
    end
    class SketchUpModel
      HYBRID_RENDER = 1
      attr_accessor :current_scene, :render_mode, :display_background, :preserve_scale_on_resize, :scale
      attr_reader :caminho, :caixa
      def initialize(c, b) @caminho = c; @caixa = b end
    end
    class FormattedText
      ANCHOR_TYPE_TOP_LEFT = 0
      ANCHOR_TYPE_CENTER_LEFT = 3
      ANCHOR_TYPE_CENTER_RIGHT = 5
      attr_reader :texto
      def initialize(t, _p, _a) @texto = t end
    end
    class Document
      attr_reader :page_info, :pages, :layers, :itens, :salvo
      def initialize; @page_info = PageInfo.new; @pages = Pages.new; @layers = [:camada]; @itens = []; end
      def add_entity(e, l, p) @itens << [e, l, p]; e end
      def save(c) @salvo = c; File.write(c, 'layout'); self.class.ultimo = self; true end
      class << self; attr_accessor :ultimo; end
    end
  end
  module ::Geom
    class Bounds2d
      attr_reader :x, :y, :width, :height
      def initialize(x, y, w, h) @x = x; @y = y; @width = w; @height = h end
    end
    class Point2d
      def initialize(x, y) @x = x; @y = y end
    end
  end

  def test_diagramar_vistas_cortes_e_isometrica
    cenas = [{ 'nome' => '01 Vista frontal', 'indice' => 1, 'tipo' => 'vista', 'w' => 2600, 'h' => 1200 },
             { 'nome' => '02 Vista lateral esquerda', 'indice' => 2, 'tipo' => 'vista', 'w' => 900, 'h' => 1200 },
             { 'nome' => '03 Vista lateral direita', 'indice' => 3, 'tipo' => 'vista', 'w' => 900, 'h' => 1200 },
             { 'nome' => '04 Vista superior', 'indice' => 4, 'tipo' => 'vista', 'w' => 2600, 'h' => 900 }] +
            (5..9).map { |i| { 'nome' => "0#{i} Corte lateral #{(60 + i).chr} · módulo 1 · 60 cm", 'indice' => i, 'tipo' => 'corte', 'w' => 900, 'h' => 1200 } } +
            [{ 'nome' => '10 Isométrica', 'indice' => 10, 'tipo' => 'iso', 'w' => 3000, 'h' => 2000 }]
    fs = P.diagramar(cenas)
    assert_equal %w[vistas cortes isométrica], fs.map { |f| f['titulo'] }.uniq
    vistas = fs.select { |f| f['titulo'] == 'vistas' }
    assert_equal [20], vistas.map { |f| f['escala'] }, 'as 4 vistas numa folha, na maior escala em que cabem juntas'
    assert_equal 4, vistas.sum { |f| f['itens'].size }, 'nenhuma vista fica de fora'
    fs.each do |f|
      f['itens'].each do |it|
        assert it['x'] >= P::MARGEM - 0.01 && it['x'] + it['pw'] <= P::PAPEL[0] - P::MARGEM + 0.01, "#{it['nome']} dentro da folha"
        assert it['y'] >= P::MARGEM - 0.01 && it['y'] + it['ph'] + P::LEGENDA <= P::PAPEL[1] - P::MARGEM - P::TITULO + 0.01, "#{it['nome']} acima do título"
      end
      # nada sobreposto
      f['itens'].combination(2).each do |a, b|
        sep = a['x'] + a['pw'] <= b['x'] || b['x'] + b['pw'] <= a['x'] || a['y'] + a['ph'] + P::LEGENDA <= b['y'] || b['y'] + b['ph'] + P::LEGENDA <= a['y']
        assert sep, "#{a['nome']} e #{b['nome']} se cobrem"
      end
    end
    assert_equal 5, fs.select { |f| f['titulo'] == 'cortes' }.sum { |f| f['itens'].size }
    # móvel grande demais para tudo junto: várias folhas, todas na mesma escala
    grandes = (1..4).map { |i| { 'nome' => "0#{i} Corte frontal", 'indice' => i, 'tipo' => 'corte', 'w' => 12000, 'h' => 2700 } }
    fg = P.diagramar(grandes)
    assert fg.size > 1
    assert_equal 1, fg.map { |f| f['escala'] }.uniq.size
    assert_equal 4, fg.sum { |f| f['itens'].size }
    assert_equal 'corte lateral a · 1:20', P.legenda('05 Corte lateral A · módulo 1 · 60 cm', 20)
    assert_equal 'vista frontal · braço 2 · 1:25', P.legenda('02 Vista frontal · braço 2', 25)
  end

  def test_monta_o_layout_ao_lado_do_m01
    m.path = File.join(@marc, 'M01 - Balcao.skp')
    File.write(m.path, 'm01')
    mov = armario(0, 180, 3)
    caixa('Prateleira', 0.9, 58.2, 50, 1.8, z: 30, ents: mov.entities)
    D.criar_cenas(m)
    m.define_singleton_method(:modified?) { false }
    File.write(File.join(@marc, 'M01 - Balcao.layout'), 'o que ela já fez')
    r = D.pranchas(m)
    assert r['ok'], r['msg']
    assert_equal File.join(@marc, 'M01 - Balcao (2).layout'), r['caminho'], 'não escreve por cima do .layout que já existe'
    assert_equal 'o que ela já fez', File.read(File.join(@marc, 'M01 - Balcao.layout'), encoding: 'UTF-8')
    doc = ::Layout::Document.ultimo
    vps = doc.itens.map(&:first).grep(::Layout::SketchUpModel)
    assert_equal m.pages.size, vps.size, 'uma janela por cena'
    assert_equal (1..m.pages.size).to_a, vps.map(&:current_scene).sort
    assert vps.all? { |v| v.caminho == m.path }
    frontal = vps.find { |v| v.current_scene == 1 }
    assert_in_delta 1.0 / 10, frontal.scale, 1e-9, 'móvel de 1,8 m: as vistas cabem em 1:10 no A3'
    assert_nil vps.find { |v| m.pages.to_a[v.current_scene - 1].name.include?('Isométrica') }.scale
    assert vps.all? { |v| v.caixa.x + v.caixa.width <= 420 / 25.4 + 1e-6 && v.caixa.y + v.caixa.height <= 297 / 25.4 }
    textos = doc.itens.map(&:first).grep(::Layout::FormattedText).map(&:texto)
    assert textos.any? { |t| t.start_with?('M01 - Balcao · vistas · folha 1 de') }
    assert textos.include?('vista frontal · 1:10')
    refute textos.any? { |t| t.include?('Cliente') }, 'nada de dado do cliente (o nome da pasta tem "Cliente")'
    assert_equal 0, m.open_ops
  end

  def test_pranchas_pedem_arquivo_salvo_e_cenas
    armario(0, 60, 1)
    m.define_singleton_method(:modified?) { false }
    m.path = File.join(@marc, 'M02 - Aereo.skp')
    refute D.pranchas(m)['ok'], 'sem cenas'
    D.criar_cenas(m)
    m.define_singleton_method(:modified?) { true }
    r = D.pranchas(m)
    refute r['ok']
    assert_match(/Salve/, r['msg'])
  end
end
