#!/usr/bin/env ruby
# frozen_string_literal: true

$LOAD_PATH.unshift('lib') if Dir.exist?('lib') && !$LOAD_PATH.include?('lib')
lib_dir = File.expand_path('lib', __dir__)
$LOAD_PATH.unshift(lib_dir) if Dir.exist?(lib_dir) && !$LOAD_PATH.include?(lib_dir)

require 'modeller'
require 'jev_istemcisi'
require 'kayit_simulatoru'
require 'oyun_turu'

module Yenilik
  class Uygulama
    def initialize(girdi: $stdin, cikti: $stdout, args: ARGV)
      @girdi = girdi
      @cikti = cikti
      @args = args
      @depo = VeriDeposu.new
      JevIstemcisi.zorunlu_anahtar! if @args.include?('--canli')
      @istemci = JevIstemcisi.new
      @simulator = KayitSimulatoru.new(depo: @depo, model: @istemci)
    end

    def calistir
      if @args.include?('--olcum')
        rapor = @simulator.bes_kosu_karsilastir
        @cikti.puts @simulator.rapor_tablosu(rapor)
        return
      end

      baslik_yazdir

      loop do
        menu_yazdir
        @cikti.print "\nSeçiminiz (1-3 veya Q): "
        satir = @girdi.gets or break
        secim = satir.encode('UTF-8', invalid: :replace, undef: :replace).sub("\uFEFF", '').strip.downcase

        case secim
        when '1'
          rapor = @simulator.bes_kosu_karsilastir
          @cikti.puts "\n#{@simulator.rapor_tablosu(rapor)}"
        when '2'
          OyunTuru.new(depo: @depo, model: @istemci, girdi: @girdi, cikti: @cikti).baslat
        when '3'
          vaka_karti_yazdir
        when 'q', 'cikis'
          break
        else
          @cikti.puts '⚠️  Geçersiz seçim. Lütfen 1, 2, 3 veya Q girin.'
        end
      end

      @cikti.puts "\n👋 Ders Seçim Haftası TRIZ + Jev CLI kapatıldı."
    end

    private

    def baslik_yazdir
      v = @depo.vaka
      @cikti.puts <<~BASLIK

        ==================================================================================
         🎓 YZM379 VAKA #27: #{v.fetch(:ad)}
        ==================================================================================
         Öğrenci     : #{v.fetch(:ogrenci)}
         Karar Motoru: #{@istemci.karar_kaynagi}
         ↑ İyileşen  : #{v.fetch(:iyilesen)}
         ↓ Bozulan   : #{v.fetch(:bozulan)}
         TRIZ Çözümü : #{v.fetch(:triz_cozum)}
        ----------------------------------------------------------------------------------
      BASLIK
    end

    def menu_yazdir
      @cikti.puts <<~MENU

        [1] 5 Koşuluk Önce / Sonra Kayıt Yükü Simülasyonu & Ölçüm Tablosu
        [2] Jev Karar Noktası İnteraktif Oyunu (Paralel Thread + Canlı ms + Karne)
        [3] Vaka Kartı, Seçenekler (data/) ve TRIZ Matris Hücreleri
        [Q] Çıkış
      MENU
    end

    def vaka_karti_yazdir
      v = @depo.vaka
      @cikti.puts <<~KART

        📋 VAKA KARTI (##{v.fetch(:numara)})
          • Problem         : #{v.fetch(:ad)}
          • Kim Acı Çekiyor : #{v.fetch(:kim_aci_cekiyor)}
          • ↑ İyileşen      : #{v.fetch(:iyilesen)}
          • ↓ Bozulan       : #{v.fetch(:bozulan)}
          • TRIZ Çözümü     : #{v.fetch(:triz_cozum)}
          • Jev Karar Sorusu: #{@depo.karar_sorusu}
          • Kapalı Seçenekler (data/secenekler.yml):
        #{@depo.secenekler.map { |s| "      - [#{s.kod}] #{s.etiket}: #{s.aciklama}" }.join("\n")}
          • TRIZ Matris Kontrolü:
              [:ayni_anda_erisim, :sistem_kararliligi] -> #{@depo.cozum_adaylari(:ayni_anda_erisim, :sistem_kararliligi).join(', ')}
              [:bilinmeyen, :hücre] (boş hücre kuralı)-> #{@depo.cozum_adaylari(:bilinmeyen, :hucre).join(', ')}
      KART
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  Yenilik::Uygulama.new.calistir
end
