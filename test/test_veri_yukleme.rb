# frozen_string_literal: true

$LOAD_PATH.unshift('test') if Dir.exist?('test') && !$LOAD_PATH.include?('test')

begin
  require_relative 'test_helper'
rescue LoadError
  require 'test_helper'
end

class TestVeriYukleme < Minitest::Test
  def setup
    @depo = Yenilik::VeriDeposu.new
  end

  def test_secenekler_yuklenir_ve_hicbiri_icerir
    etiketler = @depo.secenekler.map(&:etiket)
    assert_includes etiketler, 'Kayıt'
    assert_includes etiketler, 'Bekleme Listesi'
    assert_includes etiketler, 'Danışmana Yönlendir'
    assert_includes etiketler, 'Hiçbiri'
  end

  def test_data_define_nesneleri_donmustur
    secenek = @depo.secenekler.first
    assert secenek.frozen?
    assert_kind_of Symbol, secenek.kod

    talep = @depo.talepler.first
    assert talep.frozen?
    assert_kind_of Symbol, talep.beklenen_karar
  end

  def test_matris_dolu_ve_bos_hucre_cokmez
    dolu = @depo.cozum_adaylari(:ayni_anda_erisim, :sistem_kararliligi)
    assert_includes dolu, :bolumleme_zaman_dilimi
    assert_includes dolu, :on_eylem_on_dogrulama

    bos = @depo.cozum_adaylari(:olmayan_parametre, :baska_parametre)
    assert_equal @depo.varsayilan_cozumler, bos
  end

  def test_secenek_bul_detect_ile_calisir
    bulunan = @depo.secenek_bul('Bekleme Listesi')
    refute_nil bulunan
    assert_equal :bekleme_listesi, bulunan.kod

    assert_nil @depo.secenek_bul('Olmayan Seçenek')
  end
end
