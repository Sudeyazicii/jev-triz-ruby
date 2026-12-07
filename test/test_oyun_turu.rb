# frozen_string_literal: true

$LOAD_PATH.unshift('test') if Dir.exist?('test') && !$LOAD_PATH.include?('test')

begin
  require_relative 'test_helper'
rescue LoadError
  require 'test_helper'
end

class TestOyunTuru < Minitest::Test
  def setup
    @depo = Yenilik::VeriDeposu.new
  end

  def test_ceza_hesapla_range_kurallari
    assert_equal 0, Yenilik::OyunTuru.ceza_hesapla(0)
    assert_equal 1, Yenilik::OyunTuru.ceza_hesapla(0.05)
    assert_equal 2, Yenilik::OyunTuru.ceza_hesapla(0.25)
    assert_equal 5, Yenilik::OyunTuru.ceza_hesapla(0.60)
  end

  def test_gecersiz_girdi_tekrar_sorulur_ve_08_reddedilir
    girdi = StringIO.new("08\nabc\n2\n")
    cikti = StringIO.new
    oyun = Yenilik::OyunTuru.new(depo: @depo, model: SahteModel.new({}), girdi: girdi, cikti: cikti)

    secilen = oyun.secenek_oku(@depo.secenekler)
    assert_equal :bekleme_listesi, secilen.kod
    assert_equal 2, cikti.string.scan('geçerli bir sayı girin').size
  end

  def test_tam_oyun_turu_karne_ve_hicbiri_uretir
    sahte_model = SahteModel.new do |_soru, _secenekler, talep|
      if talep.belirsiz
        { secenekler: [{ etiket: 'Hiçbiri', olasilik: 0.85 }, { etiket: 'Kayıt', olasilik: 0.15 }] }
      else
        { secenekler: [{ etiket: 'Kayıt', olasilik: 0.80 }, { etiket: 'Bekleme Listesi', olasilik: 0.15 }, { etiket: 'Hiçbiri', olasilik: 0.05 }] }
      end
    end

    # 5 talep için sırayla: 1, 2, 1, 1, 4 (Hiçbiri)
    girdi = StringIO.new("1\n2\n1\n1\n4\n")
    cikti = StringIO.new

    oyun = Yenilik::OyunTuru.new(depo: @depo, model: sahte_model, girdi: girdi, cikti: cikti)
    oyun.baslat

    out = cikti.string
    assert_includes out, 'OYUN KARNESİ'
    assert_includes out, "Model 'Hiçbiri' dedi"
    assert_includes out, 'Toplam Ceza'
    assert_includes out, 'Kazanılan Rozet'
  end
end
