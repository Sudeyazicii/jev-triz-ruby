# frozen_string_literal: true

require 'net/http'
require 'uri'
require 'json'

module Yenilik
  # Tarif 9: Anlamlı hata hiyerarşisi
  class JevHatasi < StandardError; end
  class AgHatasi < JevHatasi; end

  class JevIstemcisi
    TYPESAFE_ENDPOINT = 'https://api.typesafe.ai/v1/systemone'
    DEFAULT_GEMINI_MODEL = 'gemini-2.5-flash'
    TIMEOUT_SAN = 15

    attr_reader :jev_anahtari, :gemini_anahtari, :endpoint_uri

    # Tarif 13 & 15: ENV.fetch ile anahtar okuma; testte http bağımlılığı enjekte edilebilir
    def initialize(
      jev_anahtari: nil,
      gemini_anahtari: nil,
      endpoint: nil,
      http: Net::HTTP
    )
      @jev_anahtari = temizle(jev_anahtari) ||
                      temizle(ENV.fetch('JEV_API_KEY', nil)) ||
                      temizle(ENV.fetch('DECISION_API_KEY', nil))
      @gemini_anahtari = temizle(gemini_anahtari) ||
                         temizle(ENV.fetch('GEMINI_API_KEY', nil))
      @endpoint_uri = URI.parse(endpoint || ENV.fetch('DECISION_ENDPOINT', TYPESAFE_ENDPOINT))
      @http_sinifi = http
    end

    def canli_api?
      !@jev_anahtari.nil? || !@gemini_anahtari.nil?
    end

    def karar_kaynagi
      if @jev_anahtari
        'TypeSafe Jev API (Canlı System 1)'
      elsif @gemini_anahtari
        "Gemini Decision API (#{ENV.fetch('GEMINI_MODEL', DEFAULT_GEMINI_MODEL)})"
      else
        'Yerel Deterministik Karar Motoru (JEV_API_KEY tanımsız)'
      end
    end

    # Tarif 7: CLOCK_MONOTONIC + yield ile süre ölçümü (Time.now YASAK)
    def self.olc
      t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)
      sonuc = yield
      sure = (Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond) - t0).round(3)
      [sonuc, [sure, 0.01].max]
    end

    # Tarif 5: Pattern matching (case/in) ile yanıt ayrıştırma ve "Hiçbiri" kontrolü
    def self.ayristir(yanit)
      case yanit
      in { secenekler: [*, { etiket: 'Hiçbiri', olasilik: (0.5..) => p }, *] }
        [:hicbiri, p, yanit[:secenekler]]
      in { secenekler: [{ etiket: String, olasilik: Float }, *] => secenekler }
        dagilim = secenekler.to_h { |s| [s[:etiket], s[:olasilik]] }
        en_guclu_etiket, en_guclu_olasilik = dagilim.max_by(&:last)
        if en_guclu_etiket == 'Hiçbiri' || en_guclu_olasilik < 0.35
          [:hicbiri, en_guclu_olasilik, dagilim]
        else
          [:tamam, dagilim]
        end
      in { hata: { mesaj: String => mesaj } }
        raise JevHatasi, mesaj
      else
        raise JevHatasi, "Beklenmeyen model yanıt biçimi: #{yanit.inspect}"
      end
    end

    # Kapalı seçenekli karar çağrısı; aynı arayüz (#sec) SahteModel tarafından da uygulanır (Tarif 15)
    def sec(soru, secenekler, durum: nil)
      ham_yanit = if @jev_anahtari
                    guvenli_istek { typesafe_jev_cagir(soru, secenekler, durum) }
                  elsif @gemini_anahtari
                    guvenli_istek { gemini_decision_cagir(soru, secenekler, durum) }
                  else
                    yerel_deterministik_karar(durum, secenekler)
                  end

      ham_yanit
    end

    # Tarif 13: Zorunlu canlı anahtar denetimi (isteğe bağlı --canli modu için)
    def self.zorunlu_anahtar!
      ENV.fetch('JEV_API_KEY') do
        ENV.fetch('GEMINI_API_KEY') do
          abort <<~MESAJ
            JEV_API_KEY veya GEMINI_API_KEY tanımlı değil.
            Canlı karar modeli için kabuğunuzda ayarlayın:
              export JEV_API_KEY="..."   (PowerShell: `$env:JEV_API_KEY="..."`)
            Anahtarı koda, README'ye veya git geçmişine yazmayın.
          MESAJ
        end
      end
    end

    private

    def temizle(deger)
      return nil if deger.nil?

      s = deger.to_s.strip
      s.empty? ? nil : s
    end

    # Tarif 9: Ağ hatalarında retry (3 deneme) ve kök nedeni (.cause) koruyan AgHatasi
    def guvenli_istek(deneme_hakki: 3)
      deneme = 0
      begin
        deneme += 1
        yield
      rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED => e
        retry if deneme < deneme_hakki
        raise AgHatasi, "Karar modeline ulaşılamadı (#{e.class}). Bağlantınızı ve anahtarınızı kontrol edin."
      end
    end

    def typesafe_jev_cagir(soru, secenekler, durum)
      kriterler = secenekler.each_with_object({}) do |s, h|
        h[s.kod.to_s] = "#{s.etiket}: #{s.aciklama}"
      end

      govde = {
        model: ENV.fetch('JEV_MODEL', 'jev-latest'),
        state: durum.to_s,
        questions: {
          karar: {
            type: 'choice',
            instructions: soru.to_s,
            criteria: kriterler
          }
        }
      }

      yanit = json_post(@endpoint_uri, govde, basliklar: { 'Authorization' => "Bearer #{@jev_anahtari}" })
      unless yanit.is_a?(Net::HTTPSuccess)
        return { hata: { mesaj: "TypeSafe Jev HTTP #{yanit.code} hatası" } }
      end

      ayrisan = JSON.parse(yanit.body)
      ham_olasiliklar = ayrisan.dig('answers', 'karar', 'probabilities') ||
                        ayrisan.dig('answers', 'decision', 'probabilities') ||
                        ayrisan['probabilities'] ||
                        {}

      api_olasilik_formatla(ham_olasiliklar, secenekler)
    end

    def gemini_decision_cagir(soru, secenekler, durum)
      model_adi = ENV.fetch('GEMINI_MODEL', DEFAULT_GEMINI_MODEL)
      uri = URI.parse("https://generativelanguage.googleapis.com/v1beta/models/#{model_adi}:generateContent?key=#{@gemini_anahtari}")

      kodlar = secenekler.map { |s| s.kod.to_s }
      aday_satirlari = secenekler.map { |s| "- #{s.kod}: #{s.etiket} (#{s.aciklama})" }.join("\n")

      ozellikler = kodlar.each_with_object({}) { |k, h| h[k] = { type: 'NUMBER' } }

      govde = {
        systemInstruction: {
          parts: [{ text: 'Sen bir System 1 karar modelisin. Yalnızca kapalı seçenekler için toplamı 1.0 olan kalibreli olasılık JSON çıktısı üret.' }]
        },
        contents: [{
          parts: [{ text: "Soru: #{soru}\nDurum: #{durum}\nSeçenekler:\n#{aday_satirlari}" }]
        }],
        generationConfig: {
          temperature: 0.0,
          thinkingConfig: { thinkingBudget: 0 },
          responseMimeType: 'application/json',
          responseSchema: {
            type: 'OBJECT',
            properties: {
              probabilities: {
                type: 'OBJECT',
                properties: ozellikler,
                required: kodlar
              }
            },
            required: ['probabilities']
          }
        }
      }

      yanit = json_post(uri, govde)
      unless yanit.is_a?(Net::HTTPSuccess)
        return { hata: { mesaj: "Gemini Decision API HTTP #{yanit.code} hatası" } }
      end

      dis_json = JSON.parse(yanit.body)
      metin = dis_json.dig('candidates', 0, 'content', 'parts', 0, 'text')
      ic_json = JSON.parse(metin.to_s)
      api_olasilik_formatla(ic_json.fetch('probabilities', {}), secenekler)
    end

    def json_post(uri, govde, basliklar: {})
      http = @http_sinifi.new(uri.host, uri.port)
      http.use_ssl = (uri.scheme == 'https')
      http.open_timeout = TIMEOUT_SAN
      http.read_timeout = TIMEOUT_SAN

      istek = Net::HTTP::Post.new(uri.request_uri)
      istek['Content-Type'] = 'application/json'
      basliklar.each { |k, v| istek[k] = v }
      istek.body = JSON.generate(govde)

      http.request(istek)
    end

    def api_olasilik_formatla(ham_olasiliklar, secenekler)
      liste = secenekler.map do |s|
        olasilik = ham_olasiliklar.fetch(s.kod.to_s) { ham_olasiliklar.fetch(s.etiket, 0.0) }.to_f
        { etiket: s.etiket, olasilik: olasilik }
      end
      { secenekler: liste }
    end

    # API anahtarı yokken rand kullanmadan deterministik alan kurallarına göre dağılım üretir
    def yerel_deterministik_karar(durum, secenekler)
      if durum.is_a?(Talep)
        puanlar = talep_icin_agirliklar(durum)
      else
        metin = durum.to_s.downcase
        puanlar = metin_icin_agirliklar(metin)
      end

      toplam = puanlar.values.sum
      toplam = 1.0 if toplam <= 0.0

      liste = secenekler.map do |s|
        { etiket: s.etiket, olasilik: (puanlar.fetch(s.kod, 0.02) / toplam).round(4) }
      end

      { secenekler: liste }
    end

    def talep_icin_agirliklar(talep)
      if talep.belirsiz || talep.kontenjan_kalan.negative?
        return { kayit: 0.05, bekleme_listesi: 0.05, danismana_yonlendir: 0.10, hicbiri: 0.80 }
      end

      if !talep.onkosul_tamam || !talep.kredi_uygun || talep.saat_cakismasi
        return { kayit: 0.06, bekleme_listesi: 0.10, danismana_yonlendir: 0.79, hicbiri: 0.05 }
      end

      if talep.kontenjan_kalan <= 0
        return { kayit: 0.05, bekleme_listesi: 0.82, danismana_yonlendir: 0.08, hicbiri: 0.05 }
      end

      if talep.kontenjan_kalan == 1
        return { kayit: 0.72, bekleme_listesi: 0.18, danismana_yonlendir: 0.05, hicbiri: 0.05 }
      end

      { kayit: 0.86, bekleme_listesi: 0.07, danismana_yonlendir: 0.04, hicbiri: 0.03 }
    end

    def metin_icin_agirliklar(metin)
      if metin.include?('belirsiz') || metin.include?('geçersiz') || metin.include?('bilinmeyen')
        { kayit: 0.05, bekleme_listesi: 0.05, danismana_yonlendir: 0.10, hicbiri: 0.80 }
      elsif metin.include?('eksik') || metin.include?('çakış') || metin.include?('aşım')
        { kayit: 0.06, bekleme_listesi: 0.10, danismana_yonlendir: 0.79, hicbiri: 0.05 }
      elsif metin.include?('kontenjan: 0') || metin.include?('dolmuş')
        { kayit: 0.05, bekleme_listesi: 0.82, danismana_yonlendir: 0.08, hicbiri: 0.05 }
      elsif metin.include?('tamam') || metin.include?('açık')
        { kayit: 0.85, bekleme_listesi: 0.08, danismana_yonlendir: 0.04, hicbiri: 0.03 }
      else
        { kayit: 0.15, bekleme_listesi: 0.15, danismana_yonlendir: 0.15, hicbiri: 0.55 }
      end
    end
  end
end
