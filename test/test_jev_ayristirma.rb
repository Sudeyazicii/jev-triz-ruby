# frozen_string_literal: true

$LOAD_PATH.unshift('test') if Dir.exist?('test') && !$LOAD_PATH.include?('test')

begin
  require_relative 'test_helper'
rescue LoadError
  require 'test_helper'
end

class TestJevAyristirma < Minitest::Test
  def setup
    @depo = Yenilik::VeriDeposu.new
  end

  def test_ayristir_normal_dagilim
    yanit = {
      secenekler: [
        { etiket: 'Kayıt', olasilik: 0.80 },
        { etiket: 'Bekleme Listesi', olasilik: 0.15 },
        { etiket: 'Hiçbiri', olasilik: 0.05 }
      ]
    }
    durum, dagilim = Yenilik::JevIstemcisi.ayristir(yanit)
    assert_equal :tamam, durum
    assert_in_delta 0.80, dagilim.fetch('Kayıt'), 0.001
  end

  def test_ayristir_hicbiri_durumunda_cevap_uydurulmaz
    yanit = {
      secenekler: [
        { etiket: 'Kayıt', olasilik: 0.25 },
        { etiket: 'Hiçbiri', olasilik: 0.75 }
      ]
    }
    durum, olasilik = Yenilik::JevIstemcisi.ayristir(yanit)
    assert_equal :hicbiri, durum
    assert_in_delta 0.75, olasilik, 0.001
  end

  def test_ayristir_hata_nesnesinde_jev_hatasi_firlatir
    assert_raises(Yenilik::JevHatasi) do
      Yenilik::JevIstemcisi.ayristir({ hata: { mesaj: 'Geçersiz istek' } })
    end
  end

  def test_sahte_http_ile_typesafe_jev_yaniti_ayristirilir
    sahte_yanit_govdesi = JSON.generate({
      'model' => 'jev-latest',
      'answers' => {
        'karar' => {
          'type' => 'choice',
          'probabilities' => {
            'kayit' => 0.10,
            'bekleme_listesi' => 0.82,
            'danismana_yonlendir' => 0.05,
            'hicbiri' => 0.03
          }
        }
      }
    })

    http_yaniti = Net::HTTPSuccess.new('1.1', '200', 'OK')
    http_yaniti.instance_variable_set(:@read, true)
    http_yaniti.define_singleton_method(:body) { sahte_yanit_govdesi }

    sahte_http_sinifi = Class.new do
      define_method(:initialize) { |_h, _p| }
      define_method(:use_ssl=) { |_| }
      define_method(:open_timeout=) { |_| }
      define_method(:read_timeout=) { |_| }
      define_method(:request) { |_req| http_yaniti }
    end

    istemci = Yenilik::JevIstemcisi.new(jev_anahtari: 'sahte_anahtar', http: sahte_http_sinifi)
    ham = istemci.sec(@depo.karar_sorusu, @depo.secenekler, durum: @depo.talepler[1])
    durum, dagilim = Yenilik::JevIstemcisi.ayristir(ham)

    assert_equal :tamam, durum
    assert_in_delta 0.82, dagilim.fetch('Bekleme Listesi'), 0.001
  end

  def test_ag_hatasinda_uc_deneme_retry_ve_cause_korunur
    deneme_sayisi = 0
    hatali_http = Class.new do
      define_method(:initialize) { |_h, _p| }
      define_method(:use_ssl=) { |_| }
      define_method(:open_timeout=) { |_| }
      define_method(:read_timeout=) { |_| }
      define_method(:request) do |_req|
        deneme_sayisi += 1
        raise Net::ReadTimeout, 'zaman aşımı'
      end
    end

    istemci = Yenilik::JevIstemcisi.new(jev_anahtari: 'sahte_anahtar', http: hatali_http)
    hata = assert_raises(Yenilik::AgHatasi) do
      istemci.sec(@depo.karar_sorusu, @depo.secenekler, durum: 'test')
    end

    assert_equal 3, deneme_sayisi
    assert_instance_of Net::ReadTimeout, hata.cause
  end

  def test_olc_CLOCK_MONOTONIC_ile_pozitif_ms_doner
    sonuc, sure_ms = Yenilik::JevIstemcisi.olc { 2 + 2 }
    assert_equal 4, sonuc
    assert sure_ms > 0.0
  end
end
