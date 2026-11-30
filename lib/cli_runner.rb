# frozen_string_literal: true

require_relative 'triz_matrix'
require_relative 'decision_client'
require_relative 'scorecard'

module Yenilik
  class CliRunner
    PRESET_SCENARIOS = [
      {
        id: '1',
        title: 'Performans & Gecikme Krizi',
        intent: 'Uygulamam çok yavaş, yüksek trafik altında API istekleri zaman aşımına uğruyor.'
      },
      {
        id: '2',
        title: 'Yapay Zeka & Code Review Tıkanması',
        intent: 'AI ile günde 10.000 satır kod üretiyoruz, PR inceleme ve kalite kontrol süreci felç oldu.'
      },
      {
        id: '3',
        title: 'Bellek Sızıntısı & Bulut Maliyetleri',
        intent: 'Sunucularda bellek kullanımı sürekli tırmanıyor, Kubernetes podları OOMKilled ile çöküyor.'
      },
      {
        id: '4',
        title: 'Mikroservis Ağ & Tutarlılık Krizi',
        intent: 'Mikroservisler arası RPC çağrılarında ağ hataları ve dağıtık veri tutarsızlıkları artıyor.'
      },
      {
        id: '5',
        title: 'Karmaşıklık & Bilişsel Aşırı Yük',
        intent: 'Kod tabanı aşırı soyutlandı, yeni bir özellik geliştirmek veya hata ayıklamak işkenceye döndü.'
      }
    ].freeze

    attr_reader :matrix, :client, :input_io, :output_io

    def initialize(matrix: TrizMatrix.new, client: DecisionClient.new, input_io: $stdin, output_io: $stdout)
      @matrix = matrix
      @client = client
      @input_io = input_io
      @output_io = output_io
    end

    def run
      print_welcome_banner

      loop do
        scorecard = Scorecard.new

        # Adım 1: Niyet / Problem Girişi
        scenario = step_1_gather_intent
        break if scenario.nil?

        # Adım 2: İyileştirilecek Problem Seçimi (Kullanıcı vs. Model)
        user_problem, model_problem_res = step_2_select_problem(scenario[:intent])
        scorecard.record_step(
          step_name: 'İyileştirilecek Problem',
          user_key: user_problem[:key],
          user_label: user_problem[:label],
          model_result: model_problem_res
        )

        # Adım 3a: Çelişki / Bozulan Problem (Kullanıcı vs. Model)
        user_contradiction, model_contradiction_res = step_3a_select_contradiction(
          scenario[:intent],
          user_problem[:key]
        )
        scorecard.record_step(
          step_name: 'Çelişki (Bozulan Parametre)',
          user_key: user_contradiction[:key],
          user_label: user_contradiction[:label],
          model_result: model_contradiction_res
        )

        # Adım 3b: TRIZ Çözüm Adayı Seçimi (Kullanıcı vs. Model)
        user_solution, model_solution_res = step_3b_select_solution(
          scenario[:intent],
          user_problem[:key],
          user_contradiction[:key]
        )
        scorecard.record_step(
          step_name: 'TRIZ Çözüm İlkesi',
          user_key: user_solution[:key],
          user_label: user_solution[:label],
          model_result: model_solution_res
        )

        # Adım 4: Karne ve Oyunlaştırma Çıktısı
        output_io.puts scorecard.render_terminal_scorecard(scenario[:title])

        # Yeni tur sorgusu
        output_io.print "\n🔁 Başka bir senaryo denemek ister misiniz? (E/H) [H]: "
        continue_ans = read_input&.downcase
        break unless %w[e evet y yes].include?(continue_ans)
      end

      output_io.puts "\n👋 Yenilik Algoritması sonlandırıldı. Başarılı mühendislikler!\n"
    end

    private

    def print_welcome_banner
      output_io.puts "\n" + ("=" * 82)
      output_io.puts " 🚀 YAZILIM MÜHENDİSLİĞİ İÇİN YENİLİK ALGORİTMASI (TRIZ + SYSTEM 1 JEV) 🚀 "
      output_io.puts ("=" * 82)
      output_io.puts "Hız: Düşünce Hızı vs. Işık Hızı | System 1 Karar Modeli vs. TRIZ Çelişki Matrisi"
      output_io.puts "Motor Durumu: #{client.live_api_configured? ? '🟢 CANLI API (TypeSafe Jev/Decision API)' : '🟡 YEREL REFLEKS MOTORU (System 1 Calibrated Engine)'}"
      output_io.puts ("-" * 82)
    end

    def step_1_gather_intent
      output_io.puts "\n[ADIM 1] — NİYET VE PROBLEM GİRİŞİ"
      output_io.puts "Aşağıdaki hazır senaryolardan birini seçin veya '0' yazarak kendi probleminizi girin:"
      PRESET_SCENARIOS.each do |s|
        output_io.puts "  [#{s[:id]}] #{s[:title]}: \"#{s[:intent]}\""
      end
      output_io.puts "  [0] Kendi problemimi / niyetimi serbest metin olarak yazacağım"
      output_io.puts "  [Q] Çıkış"

      output_io.print "\nSeçiminiz (1-5, 0 veya Q): "
      choice = read_input

      return nil if choice.nil? || choice.downcase == 'q'

      if choice == '0'
        output_io.print "\nLütfen yaşadığınız yazılım mühendisliği problemini yazın: "
        custom_text = read_input
        custom_text = 'Uygulamam çok yavaş' if custom_text.nil? || custom_text.strip.empty?
        { title: 'Özel Mühendislik Problemi', intent: custom_text.strip }
      else
        found = PRESET_SCENARIOS.find { |s| s[:id] == choice }
        found || PRESET_SCENARIOS.first
      end
    end

    def step_2_select_problem(intent)
      output_io.puts "\n[ADIM 2] — İYİLEŞTİRİLECEK ASIL PROBLEMİ SEÇİN (Kullanıcı vs. Karar Modeli)"
      output_io.puts "Niyet: \"#{intent}\""
      output_io.puts "Siz seçiminizi yaparken System 1 modeli arka planda kalibre olasılıklarını hesaplar."

      options = matrix.problems_with_fail_closed
      display_options(options)

      output_io.print "\nSizin Tercihiniz (1-#{options.size}): "
      selected_idx = read_option_index(options.size)
      user_choice = options[selected_idx]

      # Paralelde Karar Modeli Seçimi
      output_io.puts "⚡ System 1 karar modeli seçenekleri değerlendiriyor..."
      model_result = client.decide(prompt: intent, options: options, step: :problem)

      [user_choice, model_result]
    end

    def step_3a_select_contradiction(intent, problem_key)
      output_io.puts "\n[ADIM 3A] — BOZULAN PARAMETREYİ (ÇELİŞKİYİ) SEÇİN"
      output_io.puts "TRIZ Sorusu: \"Bu problemi çözerken ne bozulur veya negatif etkilenir?\""

      options = matrix.contradictions_for(problem_key)
      display_options(options)

      output_io.print "\nSizin Tercihiniz (1-#{options.size}): "
      selected_idx = read_option_index(options.size)
      user_choice = options[selected_idx]

      prompt = "#{intent} | İyileştirilmek istenen: #{problem_key}"
      output_io.puts "⚡ Model çelişki adayları için olasılık dağılımı üretiyor..."
      model_result = client.decide(prompt: prompt, options: options, step: :contradiction)

      [user_choice, model_result]
    end

    def step_3b_select_solution(intent, problem_key, contradiction_key)
      output_io.puts "\n[ADIM 3B] — TRIZ ÇÖZÜM ADAYINI SEÇİN"
      output_io.puts "TRIZ Çözüm Matrisi: Bu çelişkiyi aşmak için hangi yazılım inovasyon ilkesi uygulanmalı?"

      options = matrix.solutions_for(problem_key, contradiction_key)
      display_options(options)

      output_io.print "\nSizin Tercihiniz (1-#{options.size}): "
      selected_idx = read_option_index(options.size)
      user_choice = options[selected_idx]

      prompt = "#{intent} | Problem: #{problem_key} | Çelişki: #{contradiction_key}"
      output_io.puts "⚡ Model çözüm ilkelerini ağırlıklandırıyor..."
      model_result = client.decide(prompt: prompt, options: options, step: :solution)

      [user_choice, model_result]
    end

    def display_options(options)
      output_io.puts "\nAday Seçenekler:"
      options.each_with_index do |opt, idx|
        desc = opt[:description] ? " -> #{opt[:description]}" : ""
        output_io.puts "  [#{idx + 1}] #{opt[:label]}#{desc}"
      end
    end

    def read_input
      line = input_io.gets
      return nil if line.nil?

      # PowerShell borulamasından gelebilecek görünmez UTF-8 BOM (\uFEFF) karakterini temizle
      cleaned = line.encode('UTF-8', invalid: :replace, undef: :replace).sub("\uFEFF", '')
      cleaned.strip
    end

    def read_option_index(max_size)
      val = read_input
      num = val.to_i
      if num >= 1 && num <= max_size
        num - 1
      else
        # Geçersiz girişte ilk seçeneği varsayılan al
        0
      end
    end
  end
end
