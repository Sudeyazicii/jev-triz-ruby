# frozen_string_literal: true

require_relative 'modeller'
require_relative 'jev_istemcisi'

module Yenilik
  class OyunTuru
    attr_reader :depo, :model, :girdi, :cikti, :karne

    def initialize(depo:, model:, girdi: $stdin, cikti: $stdout)
      @depo = depo
      @model = model
      @girdi = girdi
      @cikti = cikti
      @karne = []
    end

    # Tarif 2: case/when + Range (===) ile ceza puanı hesabı
    def self.ceza_hesapla(fark)
      case fark
      when 0 then 0
      when 0...0.10 then 1
      when 0.10...0.50 then 2
      else 5
      end
    end

    # Tarif 1: format + <<~ squiggly heredoc ile karne satırı
    def self.karne_satiri(adim, dagilim, secim, ceza, sira)
      model_metni = dagilim.map { |ad, p| format('%%%d %s', (p * 100).round, ad) }.join(' | ')
      <<~KARNE
        #{adim}
          Model : #{model_metni}
          Sen   : #{format('%-20s', secim)} (modelin #{sira}. tercihi) → #{ceza} ceza puanı
      KARNE
    end

    # Tarif 14: loop + Integer(..., 10, exception: false) ile güvenli girdi okuma
    def secenek_oku(adaylar)
      adaylar.each.with_index(1) { |a, i| @cikti.puts "  #{i}) #{a.etiket} — #{a.aciklama}" }

      loop do
        @cikti.print "Seçiminiz (1-#{adaylar.size}): "
        satir = @girdi.gets or return nil
        temiz = satir.encode('UTF-8', invalid: :replace, undef: :replace).sub("\uFEFF", '').strip
        no = Integer(temiz, 10, exception: false)
        return adaylar[no - 1] if no&.between?(1, adaylar.size)

        @cikti.puts "⚠️  1-#{adaylar.size} arası geçerli bir sayı girin."
      end
    end

    def baslat
      @cikti.puts "\n🎮 DERS SEÇİM HAFTASI — JEV KARAR NOKTASI OYUNU (Paralel Thread + Canlı Süre)"
      @cikti.puts "Soru: #{@depo.karar_sorusu}\n"

      @depo.talepler.each.with_index(1) do |talep, idx|
        @cikti.puts "\n--- [Talep #{idx}/#{@depo.talepler.size}] ---"
        @cikti.puts talep.ozet_metni

        # Tarif 8: Kullanıcı düşünürken model Thread.new içinde arka planda paralel çalışır
        is_parcacigi = Thread.new do
          JevIstemcisi.olc do
            JevIstemcisi.ayristir(@model.sec(@depo.karar_sorusu, @depo.secenekler, durum: talep))
          end
        end
        is_parcacigi.report_on_exception = false

        secim = secenek_oku(@depo.secenekler)
        break if secim.nil?

        (durum, sonuc_verisi), sure_ms = is_parcacigi.value

        if durum == :hicbiri
          ceza = secim.kod == :hicbiri ? 0 : 2
          @cikti.puts "\n🛡️  Model 'Hiçbiri' dedi (olasılık: %#{(sonuc_verisi * 100).round}) — cevap uydurulmadı!"
          @cikti.puts "    Sen: #{secim.etiket} → #{ceza} ceza puanı | Karar süresi: #{format('%.2f', sure_ms)} ms"
          @karne << {
            talep: talep.ogrenci_no,
            secim: secim.etiket,
            dagilim: { 'Hiçbiri' => sonuc_verisi },
            sira: secim.kod == :hicbiri ? 1 : 2,
            ceza: ceza,
            sure_ms: sure_ms
          }
          next
        end

        # Tarif 4: sort_by + with_index(1) ile model sıralaması
        siralama = sonuc_verisi.sort_by { |_, p| -p }
                               .map(&:first)
                               .each.with_index(1).to_h

        # Tarif 6: filter_map ile %10+ güçlü adayları not et
        guclu_adaylar = sonuc_verisi.filter_map { |etiket, p| etiket if p >= 0.10 }

        en_yuksek = sonuc_verisi.values.max
        secim_olasiligi = sonuc_verisi.fetch(secim.etiket, 0.0)
        fark = (en_yuksek - secim_olasiligi).round(4)
        ceza = self.class.ceza_hesapla(fark)
        sira = siralama.fetch(secim.etiket, @depo.secenekler.size)

        @karne << {
          talep: talep.ogrenci_no,
          secim: secim.etiket,
          dagilim: sonuc_verisi,
          sira: sira,
          ceza: ceza,
          sure_ms: sure_ms,
          guclu_adaylar: guclu_adaylar
        }
      end

      karne_yazdir
    end

    def karne_yazdir
      return if @karne.empty?

      @cikti.puts "\n" + ('=' * 78)
      @cikti.puts "📊 OYUN KARNESİ — DERS SEÇİM HAFTASI JEV KARAR NOKTASI"
      @cikti.puts ('=' * 78)

      @karne.each.with_index(1) do |satir, idx|
        baslik = "Talep ##{idx} [Öğrenci #{satir[:talep]}] (#{format('%.2f', satir[:sure_ms])} ms)"
        @cikti.puts self.class.karne_satiri(baslik, satir[:dagilim], satir[:secim], satir[:ceza], satir[:sira])
      end

      # Tarif 3: sum, tally ve minmax_by ile özet & rozet
      toplam_ceza = @karne.sum { |s| s[:ceza] }
      ceza_dagilimi = @karne.map { |s| s[:ceza] }.tally
      en_hizli, en_yavas = @karne.minmax_by { |s| s[:sure_ms] }
      rozet = if toplam_ceza.zero?
                "🏆 Jev'in İkizi (0 ceza)"
              elsif toplam_ceza < 5
                '⚡ Kayıt Mimarı (<5 ceza)'
              else
                '🛠️ Asi Mühendis (5+ ceza)'
              end

      @cikti.puts ('-' * 78)
      @cikti.puts "Toplam Ceza   : #{toplam_ceza} ceza puanı | Dağılım: #{ceza_dagilimi}"
      @cikti.puts "Kazanılan Rozet: #{rozet}"
      @cikti.puts "Hız Uçları     : En hızlı ##{en_hizli[:talep]} (#{format('%.2f', en_hizli[:sure_ms])} ms) | " \
                  "En yavaş ##{en_yavas[:talep]} (#{format('%.2f', en_yavas[:sure_ms])} ms)"
      @cikti.puts ('=' * 78)
    end
  end
end
