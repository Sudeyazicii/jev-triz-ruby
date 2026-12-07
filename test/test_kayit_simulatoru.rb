# frozen_string_literal: true

$LOAD_PATH.unshift('test') if Dir.exist?('test') && !$LOAD_PATH.include?('test')

begin
  require_relative 'test_helper'
rescue LoadError
  require 'test_helper'
end

class TestKayitSimulatoru < Minitest::Test
  def setup
    @depo = Yenilik::VeriDeposu.new
    @sahte_model = SahteModel.new do |_soru, _secenekler, talep|
      case talep.beklenen_karar
      when :kayit
        { secenekler: [{ etiket: 'Kayıt', olasilik: 0.86 }, { etiket: 'Bekleme Listesi', olasilik: 0.09 }, { etiket: 'Hiçbiri', olasilik: 0.05 }] }
      when :bekleme_listesi
        { secenekler: [{ etiket: 'Bekleme Listesi', olasilik: 0.84 }, { etiket: 'Kayıt', olasilik: 0.11 }, { etiket: 'Hiçbiri', olasilik: 0.05 }] }
      when :danismana_yonlendir
        { secenekler: [{ etiket: 'Danışmana Yönlendir', olasilik: 0.81 }, { etiket: 'Bekleme Listesi', olasilik: 0.14 }, { etiket: 'Hiçbiri', olasilik: 0.05 }] }
      else
        { secenekler: [{ etiket: 'Hiçbiri', olasilik: 0.80 }, { etiket: 'Kayıt', olasilik: 0.20 }] }
      end
    end
    @simulator = Yenilik::KayitSimulatoru.new(depo: @depo, model: @sahte_model)
  end

  def test_hicbiri_durumunda_program_cevap_uydurmaz
    belirsiz_talep = @depo.talepler.detect(&:belirsiz)
    sonuc = @simulator.talep_yonlendir(belirsiz_talep)

    assert_equal :guvenli_red_cevap_uydurma, sonuc.fetch(:aksiyon)
    assert_nil sonuc.fetch(:dagilim)
  end

  def test_bes_kosu_sonucunda_iyilesen_artar_ve_bozulan_azalir
    rapor = @simulator.bes_kosu_karsilastir
    assert_equal 5, rapor.fetch(:kosular).size

    once_ort = rapor.fetch(:once_ort)
    sonra_ort = rapor.fetch(:sonra_ort)

    assert sonra_ort.fetch(:basarili_erisim_orani) > once_ort.fetch(:basarili_erisim_orani),
           'TRIZ + Jev sonrasında erişim oranı artmalı'
    assert sonra_ort.fetch(:hata_orani) < once_ort.fetch(:hata_orani),
           'TRIZ + Jev sonrasında hata oranı düşmeli'
    assert sonra_ort.fetch(:kilit_cakismasi) < once_ort.fetch(:kilit_cakismasi),
           'TRIZ + Jev sonrasında kilit çakışması azalmalı'
    assert sonra_ort.fetch(:ort_yanit_ms) < once_ort.fetch(:ort_yanit_ms),
           'TRIZ + Jev sonrasında yanıt süresi düşmeli'
    assert sonra_ort.fetch(:karar_suresi_ms) > 0.0
  end

  def test_rapor_tablosu_gerekli_metrikleri_icerir
    rapor = @simulator.bes_kosu_karsilastir
    metin = @simulator.rapor_tablosu(rapor)

    assert_includes metin, 'VAKA #27: DERS SEÇİM HAFTASI'
    assert_includes metin, 'ORT.'
    assert_includes metin, 'Ortalama Jev Karar Süresi'
  end
end
