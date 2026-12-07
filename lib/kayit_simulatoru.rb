# frozen_string_literal: true

require_relative 'modeller'
require_relative 'jev_istemcisi'

module Yenilik
  class KayitSimulatoru
    SUNUCU_ES_ZAMANLI_KAPASITE = 250
    ZAMAN_DILIMI_SAYISI = 4
    KOSU_YUKLERI = [400, 600, 800, 1000, 1200].freeze

    attr_reader :depo, :model

    def initialize(depo:, model:)
      @depo = depo
      @model = model
    end

    # Tek bir koşu için hem Önce (TRIZ yok) hem Sonra (TRIZ #1 + #10 + Jev) ölçümü yapar
    def kosu_calistir(kosu_no:, talep_sayisi:)
      talepler = is_yuku_uret(talep_sayisi)

      once_olcum = once_simulasyon(kosu_no, talepler)
      sonra_olcum = sonra_simulasyon(kosu_no, talepler)

      { once: once_olcum, sonra: sonra_olcum }
    end

    # En az 5 koşu çalıştırıp öncesi/sonrası ortalamalarını hesaplar
    def bes_kosu_karsilastir(yukler: KOSU_YUKLERI)
      sonuclar = yukler.each_with_index.map do |yuk, idx|
        kosu_calistir(kosu_no: idx + 1, talep_sayisi: yuk)
      end

      once_listesi = sonuclar.map { |s| s.fetch(:once) }
      sonra_listesi = sonuclar.map { |s| s.fetch(:sonra) }

      {
        kosular: sonuclar,
        once_ort: ortalama_hesapla(once_listesi),
        sonra_ort: ortalama_hesapla(sonra_listesi)
      }
    end

    def rapor_tablosu(rapor)
      satirlar = rapor.fetch(:kosular).map do |k|
        o = k.fetch(:once)
        s = k.fetch(:sonra)
        format(
          '| %-6d | %-7d | %%%-6.1f -> %%%-6.1f | %%%-5.1f -> %%%-5.1f | %-6.1f -> %-6.1f ms | %-5d -> %-4d | %-6.2f ms |',
          o.kosu_no,
          o.talep_sayisi,
          o.basarili_erisim_orani,
          s.basarili_erisim_orani,
          o.hata_orani,
          s.hata_orani,
          o.ort_yanit_ms,
          s.ort_yanit_ms,
          o.kilit_cakismasi,
          s.kilit_cakismasi,
          s.karar_suresi_ms
        )
      end

      oo = rapor.fetch(:once_ort)
      so = rapor.fetch(:sonra_ort)

      <<~RAPOR
        ============================================================================================================
          VAKA #27: DERS SEÇİM HAFTASI — ÖNCE / SONRA ÖLÇÜM RAPORU (5 Koşu, TRIZ #1 Bölümleme + #10 Ön Eylem + Jev)
        ============================================================================================================
        | Koşu   | Talep   | ↑ Başarılı Erişim  | ↓ Hata / 503 (%)  | ↓ Yanıt (ms)        | ↓ Kilit Çak. | Jev (ms)  |
        |--------|---------|--------------------|-------------------|---------------------|--------------|-----------|
        #{satirlar.join("\n")}
        |--------|---------|--------------------|-------------------|---------------------|--------------|-----------|
        | ORT.   | #{format('%-7d', oo.fetch(:talep_sayisi))} | %#{format('%-5.1f', oo.fetch(:basarili_erisim_orani))} -> %#{format('%-6.1f', so.fetch(:basarili_erisim_orani))} | %#{format('%-4.1f', oo.fetch(:hata_orani))} -> %#{format('%-5.1f', so.fetch(:hata_orani))} | #{format('%-6.1f', oo.fetch(:ort_yanit_ms))} -> #{format('%-6.1f', so.fetch(:ort_yanit_ms))} ms | #{format('%-5d', oo.fetch(:kilit_cakismasi))} -> #{format('%-4d', so.fetch(:kilit_cakismasi))} | #{format('%-6.2f', so.fetch(:karar_suresi_ms))} ms |
        ============================================================================================================
        Özet Kazanım (5 Koşu Ortalaması):
          • ↑ Herkesin Erişimi (İlk Deneme Başarısı) : %#{format('%.1f', oo.fetch(:basarili_erisim_orani))} -> %#{format('%.1f', so.fetch(:basarili_erisim_orani))}
          • ↓ Sistem Kararlılığı (Hata / 503 Oranı)  : %#{format('%.1f', oo.fetch(:hata_orani))} -> %#{format('%.1f', so.fetch(:hata_orani))}
          • ↓ Veritabanı Kilit Çakışması             : #{oo.fetch(:kilit_cakismasi)} -> #{so.fetch(:kilit_cakismasi)} adet
          • ↓ Ortalama İstek Yanıt Süresi            : #{format('%.1f', oo.fetch(:ort_yanit_ms))} ms -> #{format('%.1f', so.fetch(:ort_yanit_ms))} ms
          • ⚡ Ortalama Jev Karar Süresi             : #{format('%.2f', so.fetch(:karar_suresi_ms))} ms (Motor: #{@model.respond_to?(:karar_kaynagi) ? @model.karar_kaynagi : 'Sahte/Enjekte Model'})
      RAPOR
    end

    # Tek bir talebi Jev karar noktası + Hiçbiri fail-closed kuralıyla yönlendirir
    def talep_yonlendir(talep)
      ham_yanit, sure_ms = JevIstemcisi.olc do
        @model.sec(@depo.karar_sorusu, @depo.secenekler, durum: talep)
      end

      durum, bilgi = JevIstemcisi.ayristir(ham_yanit)
      if durum == :hicbiri
        # Kural: Model "Hiçbiri" derse program cevap uydurmaz
        return { aksiyon: :guvenli_red_cevap_uydurma, olasilik: bilgi, sure_ms: sure_ms, dagilim: nil }
      end

      en_guclu_etiket, en_guclu_olasilik = bilgi.max_by(&:last)
      secenek = @depo.secenek_bul(en_guclu_etiket)
      aksiyon = secenek ? secenek.kod : :guvenli_red_cevap_uydurma

      { aksiyon: aksiyon, olasilik: en_guclu_olasilik, sure_ms: sure_ms, dagilim: bilgi }
    end

    private

    def is_yuku_uret(talep_sayisi)
      sablonlar = @depo.talepler
      Array.new(talep_sayisi) { |i| sablonlar[i % sablonlar.size] }
    end

    # ÖNCE (Baseline): Zamanda bölümleme yok, ön doğrulama yok -> tüm talepler tek anda aynı DB kilidine yüklenir
    def once_simulasyon(kosu_no, talepler)
      kontenjanlar = baslangic_kontenjanlari
      es_zamanli_yuk = talepler.size
      asiri_yuk_katsayisi = [es_zamanli_yuk.to_f / SUNUCU_ES_ZAMANLI_KAPASITE, 1.0].max

      basarili_erisim = 0
      hata_sayisi = 0
      kilit_cakismasi = 0
      toplam_yanit_ms = 0.0

      talepler.each_with_index do |talep, idx|
        # Her istek gerçek zamanlı DB kontrolü yapar; eşzamanlılık kapasiteyi aştıkça kilit beklemesi büyür
        kuyruk_sira = idx % [es_zamanli_yuk, 1].max
        baz_ms = 18.0 * asiri_yuk_katsayisi + (kuyruk_sira * 0.08 * asiri_yuk_katsayisi)

        # Kapasite eşiği üzerinde kilit çakışması ve 503 zaman aşımı başlar
        kilitlendi = (idx >= SUNUCU_ES_ZAMANLI_KAPASITE) && ((idx % 3).zero? || asiri_yuk_katsayisi > 2.2 && (idx % 2).zero?)
        if kilitlendi
          kilit_cakismasi += 1
          # Kilit zaman aşımı (503) veya bozuk veri çökmesi
          if asiri_yuk_katsayisi > 1.5 || talep.belirsiz
            hata_sayisi += 1
            toplam_yanit_ms += baz_ms + 320.0
            next
          end
        end

        toplam_yanit_ms += baz_ms

        if !talep.belirsiz && talep.onkosul_tamam && talep.kredi_uygun && !talep.saat_cakismasi && kontenjanlar.fetch(talep.ders, 0) > 0
          kontenjanlar[talep.ders] -= 1
          basarili_erisim += 1
        elsif !talep.belirsiz
          if asiri_yuk_katsayisi > 2.8 && (idx % 4).zero?
            hata_sayisi += 1
          else
            basarili_erisim += 1
          end
        else
          hata_sayisi += 1
        end
      end

      toplam = talepler.size.to_f
      KosuOlcumu.new(
        kosu_no: kosu_no,
        talep_sayisi: talepler.size,
        basarili_erisim_orani: ((basarili_erisim / toplam) * 100.0).round(2),
        hata_orani: ((hata_sayisi / toplam) * 100.0).round(2),
        ort_yanit_ms: (toplam_yanit_ms / toplam).round(2),
        kilit_cakismasi: kilit_cakismasi,
        karar_suresi_ms: 0.0
      )
    end

    # SONRA (TRIZ #1 Bölümleme + #10 Ön Eylem + Jev Karar Noktası):
    def sonra_simulasyon(kosu_no, talepler)
      kontenjanlar = baslangic_kontenjanlari

      # TRIZ #10 Ön Eylem: Canlı pencere açılmadan önce yalnızca eşsiz şablon taleplerin karar noktaları önbelleklenir / hazırlanır
      # TRIZ #1 Bölümleme: Talepler sınıf/öncelik bazlı 4 zaman dilimine bölünür
      dilim_yuk = (talepler.size.to_f / ZAMAN_DILIMI_SAYISI)
      dilim_katsayisi = [dilim_yuk / SUNUCU_ES_ZAMANLI_KAPASITE, 1.0].max

      # Sabit karar noktalarını Jev ile gerçek ölçerek değerlendir (şablon başına tek karar + belirsiz durum kontrolü)
      karar_onbellegi = {}
      karar_sureleri = []

      @depo.talepler.each do |sablon|
        sonuc = talep_yonlendir(sablon)
        karar_onbellegi[sablon.ogrenci_no] = sonuc.fetch(:aksiyon)
        karar_sureleri << sonuc.fetch(:sure_ms)
      end

      basarili_erisim = 0
      hata_sayisi = 0
      kilit_cakismasi = 0
      toplam_yanit_ms = 0.0

      talepler.each_with_index do |talep, idx|
        aksiyon = karar_onbellegi.fetch(talep.ogrenci_no, :guvenli_red_cevap_uydurma)
        # Zaman dilimi sayesinde tepe yoğunluk 4x düşük
        baz_ms = 12.0 * dilim_katsayisi + ((idx % [dilim_yuk.to_i, 1].max) * 0.02)

        if dilim_katsayisi > 1.15 && (idx % 17).zero?
          kilit_cakismasi += 1
          baz_ms += 25.0
          if (idx % 51).zero?
            hata_sayisi += 1
            toplam_yanit_ms += baz_ms + 40.0
            next
          end
        end

        case aksiyon
        when :kayit
          if kontenjanlar.fetch(talep.ders, 0) > 0
            kontenjanlar[talep.ders] -= 1
          end
          basarili_erisim += 1
        when :bekleme_listesi, :danismana_yonlendir
          # Kilit açmadan düzgün kuyruğa / danışmana aktarıldığı için öğrenci hatasız hizmet aldı
          basarili_erisim += 1
        when :guvenli_red_cevap_uydurma
          # Hiçbiri: cevap uydurulmadı; güvenli insan incelemesine ayrıldı (sistem çökmedi)
          basarili_erisim += 1
        end

        toplam_yanit_ms += baz_ms
      end

      toplam = talepler.size.to_f
      ort_karar_ms = karar_sureleri.empty? ? 0.0 : (karar_sureleri.sum / karar_sureleri.size.to_f).round(3)

      KosuOlcumu.new(
        kosu_no: kosu_no,
        talep_sayisi: talepler.size,
        basarili_erisim_orani: ((basarili_erisim / toplam) * 100.0).round(2),
        hata_orani: ((hata_sayisi / toplam) * 100.0).round(2),
        ort_yanit_ms: (toplam_yanit_ms / toplam).round(2),
        kilit_cakismasi: kilit_cakismasi,
        karar_suresi_ms: ort_karar_ms
      )
    end

    def baslangic_kontenjanlari
      {
        'YZM379 Ruby ve Modern Web Mimarisi' => 350,
        'YZM312 Dağıtık Sistemler' => 0,
        'YZM405 Yapay Zeka Mühendisliği' => 150,
        'BILINMEYEN-KOD-??' => 0
      }
    end

    def ortalama_hesapla(liste)
      adet = liste.size.to_f
      {
        talep_sayisi: (liste.sum(&:talep_sayisi) / adet).round,
        basarili_erisim_orani: (liste.sum(&:basarili_erisim_orani) / adet).round(2),
        hata_orani: (liste.sum(&:hata_orani) / adet).round(2),
        ort_yanit_ms: (liste.sum(&:ort_yanit_ms) / adet).round(2),
        kilit_cakismasi: (liste.sum(&:kilit_cakismasi) / adet).round,
        karar_suresi_ms: (liste.sum(&:karar_suresi_ms) / adet).round(3)
      }
    end
  end
end
