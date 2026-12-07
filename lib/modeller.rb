# frozen_string_literal: true

require 'yaml'

module Yenilik
  # Tarif 10: Data.define ile değişmez değer nesneleri (OpenStruct YASAK)
  Secenek = Data.define(:kod, :etiket, :aciklama) do
    def initialize(kod:, etiket:, aciklama: '')
      super(kod: kod.to_sym, etiket: etiket.to_s, aciklama: aciklama.to_s)
    end

    def to_s
      etiket
    end
  end

  Talep = Data.define(
    :ogrenci_no,
    :sinif,
    :ders,
    :onkosul_tamam,
    :kredi_uygun,
    :kontenjan_kalan,
    :saat_cakismasi,
    :belirsiz,
    :aciklama,
    :beklenen_karar
  ) do
    def initialize(
      ogrenci_no:,
      sinif:,
      ders:,
      onkosul_tamam:,
      kredi_uygun:,
      kontenjan_kalan:,
      saat_cakismasi:,
      belirsiz:,
      aciklama:,
      beklenen_karar:
    )
      super(
        ogrenci_no: ogrenci_no.to_s,
        sinif: Integer(sinif),
        ders: ders.to_s,
        onkosul_tamam: !!onkosul_tamam,
        kredi_uygun: !!kredi_uygun,
        kontenjan_kalan: Integer(kontenjan_kalan),
        saat_cakismasi: !!saat_cakismasi,
        belirsiz: !!belirsiz,
        aciklama: aciklama.to_s,
        beklenen_karar: beklenen_karar.to_sym
      )
    end

    def ozet_metni
      "Öğrenci #{ogrenci_no} (#{sinif}. sınıf) | Ders: #{ders} | " \
        "Önkoşul: #{onkosul_tamam ? 'Tamam' : 'Eksik'} | " \
        "Kredi: #{kredi_uygun ? 'Uygun' : 'Aşım'} | " \
        "Kalan Kontenjan: #{kontenjan_kalan} | " \
        "Saat Çakışması: #{saat_cakismasi ? 'Var' : 'Yok'} | " \
        "Durum: #{aciklama}"
    end
  end

  KosuOlcumu = Data.define(
    :kosu_no,
    :talep_sayisi,
    :basarili_erisim_orani,
    :hata_orani,
    :ort_yanit_ms,
    :kilit_cakismasi,
    :karar_suresi_ms
  )

  class VeriDeposu
    DEFAULT_SECENEKLER_YOLU = File.expand_path('../data/secenekler.yml', __dir__)
    DEFAULT_TALEPLER_YOLU = File.expand_path('../data/talepler.yml', __dir__)

    attr_reader :vaka, :karar_sorusu, :secenekler, :matris, :varsayilan_cozumler, :talepler

    def initialize(
      secenekler_yolu: DEFAULT_SECENEKLER_YOLU,
      talepler_yolu: DEFAULT_TALEPLER_YOLU
    )
      # Tarif 11: YAML.safe_load_file + symbolize_names: true
      secenek_verisi = YAML.safe_load_file(secenekler_yolu, symbolize_names: true)
      talep_verisi = YAML.safe_load_file(talepler_yolu, symbolize_names: true)

      @vaka = secenek_verisi.fetch(:vaka).freeze
      karar_bolumu = secenek_verisi.fetch(:karar_noktasi)
      @karar_sorusu = karar_bolumu.fetch(:soru).freeze
      @secenekler = karar_bolumu.fetch(:secenekler).map { |s| Secenek.new(**s) }.freeze

      matris_bolumu = secenek_verisi.fetch(:triz_matrisi)
      @varsayilan_cozumler = matris_bolumu.fetch(:varsayilan_cozumler).map(&:to_sym).freeze

      # Tarif 12: Dizi anahtar [iyilesen, bozulan] -> cozumler
      @matris = matris_bolumu.fetch(:hucreler).to_h do |hucre|
        [[hucre.fetch(:iyilesen).to_sym, hucre.fetch(:bozulan).to_sym], hucre.fetch(:cozumler).map(&:to_sym)]
      end.freeze

      @talepler = talep_verisi.fetch(:talepler).map { |t| Talep.new(**t) }.freeze
    end

    # Tarif 12: Boş hücre çökmez, fetch bloğu ile tüm varsayılan çözümleri döner
    def cozum_adaylari(iyilesen, bozulan)
      @matris.fetch([iyilesen.to_sym, bozulan.to_sym]) { @varsayilan_cozumler }
    end

    def secenek_bul(etiket_veya_kod)
      hedef = etiket_veya_kod.to_s
      # Tarif 6: detect (select.first yerine)
      @secenekler.detect { |s| s.etiket == hedef || s.kod.to_s == hedef }
    end
  end
end
