# frozen_string_literal: true

module Yenilik
  RoundStep = Struct.new(
    :step_name,
    :user_key,
    :user_label,
    :model_result,
    :penalty_points,
    :score_earned,
    :feedback_note,
    keyword_init: true
  )

  class Scorecard
    # Tipik bir Generative LLM'in (GPT-4 / Claude / Gemini 2.0 Flash thinking/chat)
    # 3 adımlı karar zincirinde ortalama yanıt süresi (5000-8000 ms)
    GENERATIVE_LLM_BASELINE_MS = 7500.0

    attr_reader :steps, :total_penalty, :total_score

    def initialize
      @steps = []
      @total_penalty = 0
      @total_score = 0
    end

    def record_step(step_name:, user_key:, user_label:, model_result:)
      penalty, score, feedback = evaluate_step(user_key, model_result)

      step_entry = RoundStep.new(
        step_name: step_name,
        user_key: user_key,
        user_label: user_label,
        model_result: model_result,
        penalty_points: penalty,
        score_earned: score,
        feedback_note: feedback
      )

      @steps << step_entry
      @total_penalty += penalty
      @total_score += score
      step_entry
    end

    def average_latency_ms
      return 0.0 if @steps.empty?

      total_lat = @steps.sum { |s| s.model_result&.latency_ms || 0.0 }
      (total_lat / @steps.size).round(2)
    end

    def speedup_multiplier
      avg = average_latency_ms
      return 1.0 if avg <= 0.0

      (GENERATIVE_LLM_BASELINE_MS / avg).round(1)
    end

    def badge_and_rank
      case @total_penalty
      when 0
        {
          rank: 'TRIZ Büyük Ustası (Grandmaster of Innovation)',
          badge: '🏆 [ALTSHULLER ALTIN MADALYA]',
          color: "\e[32;1m", # Bright Green
          comment: 'Mükemmel karar refleksi! Tüm çelişki ve çözümlerde System 1 kalibre modelle tam hizalandınız.'
        }
      when 1..4
        {
          rank: 'Baş Sistem Mimarı (Principal Architect)',
          badge: '⚡ [SİSTEM 1 HIZ & KARAR ROZETİ]',
          color: "\e[36;1m", # Cyan
          comment: 'Çok güçlü mühendislik sezgisi. Alternatif TRIZ çözümleriyle yüksek verim yakaladınız.'
        }
      when 5..8
        {
          rank: 'Kıdemli Yazılım Mühendisi (Senior Engineer)',
          badge: '🛠️ [MÜHENDİSLİK PRATİSYENİ]',
          color: "\e[33;1m", # Yellow
          comment: 'İyi kararlar fakat bazı adımlarda yan etki ve çelişki maliyetleri gözden kaçtı.'
        }
      else
        {
          rank: 'Junior Debugger (Çelişki Öğrencisi)',
          badge: '🌱 [GELİŞİM ROZETİ]',
          color: "\e[31;1m", # Red
          comment: 'Kararlarınızda aşırı ceza puanı oluştu. Bir problemi çözerken neyin bozulduğuna dikkat edin!'
        }
      end
    end

    def evaluate_step(user_key, model_result)
      probs = model_result.probabilities || []
      sorted = probs.sort_by { |p| -p.fetch(:probability, 0.0) }
      top_candidate = sorted.first
      second_candidate = sorted[1]

      top_prob = top_candidate ? top_candidate.fetch(:probability) : 0.0
      second_prob = second_candidate ? second_candidate.fetch(:probability) : 0.0

      user_idx = sorted.find_index { |p| p.fetch(:key) == user_key }

      # Fail-closed durumu kontrolü
      if model_result.is_fail_closed
        if user_key == 'other_none'
          return [0, 100, '🛡️ Fail-Closed Koruması: Model ve siz belirsizliği doğru sezerek güvenli limanı seçtiniz. (0 Ceza)']
        else
          return [2, 70, '⚠️ Model düşük güvenle fail-closed uyarısı verdi, siz risk alarak aday seçtiniz. (2 Ceza)']
        end
      end

      case user_idx
      when 0
        percent = (top_prob * 100.0).round(1)
        [0, 100, "🎯 Kusursuz Uyum! Model %#{percent} ile '#{top_candidate.fetch(:label)}' demişti. (0 Ceza)"]
      when 1
        sec_percent = (second_prob * 100.0).round(1)
        top_percent = (top_prob * 100.0).round(1)
        [2, 75, "💡 Mantıklı Alternatif! Model %#{top_percent} ile '#{top_candidate.fetch(:label)}' (2. güçlü: %#{sec_percent} '#{second_candidate.fetch(:label)}') demişti. (2 Ceza)"]
      when 2
        top_percent = (top_prob * 100.0).round(1)
        [4, 40, "⚖️ Orta Düzey Seçim. Model %#{top_percent} ile '#{top_candidate.fetch(:label)}' tercih etti. (4 Ceza)"]
      else
        top_percent = (top_prob * 100.0).round(1)
        [6, 15, "❌ Çelişkili Karar! Model %#{top_percent} ile '#{top_candidate.fetch(:label)}' seçmişti. (6 Ceza)"]
      end
    end

    # Formatlanmış Terminal Karne Çıktısı
    def render_terminal_scorecard(scenario_title = "Özel Mühendislik Problemi")
      rank_info = badge_and_rank
      avg_lat = average_latency_ms
      speedup = speedup_multiplier

      output = []
      output << "\n" + ("=" * 82)
      output << "                     📊 YAZILIM MÜHENDİSLİĞİ TRIZ KARNESİ                     "
      output << ("=" * 82)
      output << "Senaryo / Niyet : #{scenario_title}"
      output << "Model Motoru    : #{@steps.first&.model_result&.source || 'TypeSafe Jev Decision API'}"
      output << ("-" * 82)

      @steps.each_with_index do |step, idx|
        probs = step.model_result.probabilities || []
        top_item = probs.first || { label: 'Yok', probability: 0.0 }
        sec_item = probs[1] || { label: 'Yok', probability: 0.0 }
        top_pct = (top_item.fetch(:probability, 0.0) * 100.0).round(1)
        sec_pct = (sec_item.fetch(:probability, 0.0) * 100.0).round(1)
        lat_ms = (step.model_result.latency_ms || 0.0).round(2)

        output << "Adım #{idx + 1} [#{step.step_name}]:"
        output << "  • Sizin Seçiminiz : #{step.user_label}"
        output << "  • Model Kararı    : %#{top_pct} #{top_item.fetch(:label)}"
        output << "    (2. Güçlü Aday) : %#{sec_pct} #{sec_item.fetch(:label)}"
        output << "  • Model Yanıt Hızı: #{format('%.2f', lat_ms)} ms (Canlı Ölçüm)"
        output << "  • Değerlendirme   : #{step.feedback_note}"
        output << "  • Ceza / Puan     : +#{step.penalty_points} Ceza Puanı | Kazanılan: #{step.score_earned} Puan"
        output << ("-" * 82)
      end

      output << "\n📈 OYUNLAŞTIRMA VE HIZ PERFORMANS ÖZETİ:"
      output << "  • Toplam Ceza Puanı : #{@total_penalty} ceza puanı"
      output << "  • Toplam Başarı Skoru: #{@total_score} / 300 puan"
      output << "  • Seviye / Unvan     : #{rank_info[:color]}#{rank_info[:rank]}\e[0m"
      output << "  • Kazanılan Rozet    : #{rank_info[:badge]}"
      output << "  • Jüri Yorumu        : #{rank_info[:comment]}"
      output << "\n⚡ HIZ VE PERFORMANS KARŞILAŞTIRMASI (System 1 vs. System 2):"
      output << "  • Model Yanıt Süresi (Ortalama)   : #{format('%.2f', avg_lat)} ms (Process.clock_gettime canlı ölçüm)"
      output << "  • Tipik Generative LLM Süresi     : #{GENERATIVE_LLM_BASELINE_MS.to_i} ms (~5.000–11.000 ms aralığı)"
      output << "  • Hız Çarpanı (Speedup)           : 🚀 \e[32;1m#{speedup}x DAHA HIZLI\e[0m"
      output << "  • Neden Hızlı?                     : Sayfalarca metin üretmek (token streaming) yerine,"
      output << "                                      önceden tanımlı aday kümesi üzerinde tek-adımda"
      output << "                                      kalibreli olasılık dağılımı hesaplanır."
      output << "                                      (Canlı TypeSafe Jev API ~100–250 ms; yerel motor ~<1 ms)"
      output << ("=" * 82) + "\n"

      output.join("\n")
    end
  end
end
