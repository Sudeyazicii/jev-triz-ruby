# frozen_string_literal: true

require 'net/http'
require 'uri'
require 'json'

module Yenilik
  DecisionResult = Struct.new(
    :selected_key,
    :probabilities,
    :latency_ms,
    :source,
    :is_fail_closed,
    keyword_init: true
  )

  class DecisionClient
    DEFAULT_TIMEOUT_SEC = 5
    FAIL_CLOSED_CONFIDENCE_THRESHOLD = 0.22
    TYPESAFE_ENDPOINT = 'https://api.typesafe.ai/v1/systemone'
    DEFAULT_GEMINI_MODEL = 'gemini-2.5-flash'

    attr_reader :api_key, :gemini_api_key, :endpoint_uri

    def initialize(api_key: nil, gemini_api_key: nil, endpoint: nil)
      @api_key = normalize_key(api_key) ||
                 normalize_key(ENV.fetch('JEV_API_KEY', nil)) ||
                 normalize_key(ENV.fetch('DECISION_API_KEY', nil))
      @gemini_api_key = normalize_key(gemini_api_key) ||
                        normalize_key(ENV.fetch('GEMINI_API_KEY', nil))

      raw_endpoint = endpoint || ENV.fetch('DECISION_ENDPOINT', nil) || TYPESAFE_ENDPOINT
      @endpoint_uri = URI.parse(raw_endpoint)
    end

    def live_api_configured?
      !@api_key.nil? || !@gemini_api_key.nil?
    end

    def engine_mode_label
      if @api_key
        '🟢 CANLI API (TypeSafe Jev System One API)'
      elsif @gemini_api_key
        '🟢 CANLI API (Gemini Structured Decision API)'
      else
        '🟡 YEREL REFLEKS MOTORU (System 1 Calibrated Engine - API Anahtarsız)'
      end
    end

    # Karar motoru çağrısı:
    # prompt: String (Kullanıcının niyeti veya bağlam)
    # options: Array<Hash> ({ key:, label:, description: })
    # step: Symbol (:problem, :contradiction, :solution)
    def decide(prompt:, options:, step: :problem)
      start_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)

      result = if @api_key
                 call_typesafe_jev_api(prompt, options, step)
               elsif @gemini_api_key
                 call_gemini_decision_api(prompt, options, step)
               else
                 calibrated_system1_evaluation(prompt, options, step)
               end

      elapsed_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - start_time) * 1000.0).round(2)
      measured_latency = result.latency_ms || [elapsed_ms, 0.01].max

      DecisionResult.new(
        selected_key: result.selected_key,
        probabilities: result.probabilities,
        latency_ms: measured_latency.round(2),
        source: result.source,
        is_fail_closed: result.is_fail_closed
      )
    rescue StandardError => e
      fallback_with_error(options, e)
    end

    private

    def normalize_key(value)
      return nil if value.nil?

      stripped = value.to_s.strip
      stripped.empty? ? nil : stripped
    end

    def call_typesafe_jev_api(prompt, options, step)
      criteria = options.each_with_object({}) do |opt, hash|
        hash[opt.fetch(:key)] = opt.fetch(:label)
      end

      payload = {
        model: ENV.fetch('JEV_MODEL', 'jev-latest'),
        state: prompt.to_s,
        questions: {
          decision: {
            type: 'choice',
            instructions: instruction_for_step(step),
            criteria: criteria
          }
        }
      }

      response = post_json(endpoint_uri, payload, headers: { 'Authorization' => "Bearer #{@api_key}" })

      if response.is_a?(Net::HTTPSuccess)
        parsed = JSON.parse(response.body)
        extract_api_probabilities(parsed, options, source: 'TypeSafe Jev API (Live)')
      else
        fallback_from_http_error(prompt, options, step, response.code)
      end
    end

    def call_gemini_decision_api(prompt, options, step)
      model_name = ENV.fetch('GEMINI_MODEL', DEFAULT_GEMINI_MODEL)
      uri = URI.parse("https://generativelanguage.googleapis.com/v1beta/models/#{model_name}:generateContent?key=#{@gemini_api_key}")

      candidate_keys = options.map { |opt| opt.fetch(:key) }
      candidates_text = options.map { |opt| "- #{opt.fetch(:key)}: #{opt.fetch(:label)}" }.join("\n")

      system_instruction = <<~TEXT.strip
        Sen bir System 1 karar motorusun. Serbest metin üretme.
        Verilen problem bağlamı için aşağıdaki aday anahtarların her birine 0.0 ile 1.0 arasında
        toplamı 1.0 olacak şekilde kalibre olasılık puanı ver ve en uygun seçeneği belirle.
      TEXT

      user_prompt = <<~TEXT.strip
        Adım: #{instruction_for_step(step)}
        Bağlam: #{prompt}
        Adaylar:
        #{candidates_text}
      TEXT

      prob_properties = candidate_keys.each_with_object({}) do |k, hash|
        hash[k] = { type: 'NUMBER' }
      end

      payload = {
        systemInstruction: { parts: [{ text: system_instruction }] },
        contents: [{ parts: [{ text: user_prompt }] }],
        generationConfig: {
          temperature: 0.0,
          responseMimeType: 'application/json',
          responseSchema: {
            type: 'OBJECT',
            properties: {
              selected_key: { type: 'STRING', enum: candidate_keys },
              probabilities: {
                type: 'OBJECT',
                properties: prob_properties,
                required: candidate_keys
              }
            },
            required: %w[selected_key probabilities]
          }
        }
      }

      response = post_json(uri, payload)

      if response.is_a?(Net::HTTPSuccess)
        parsed = JSON.parse(response.body)
        json_text = parsed.dig('candidates', 0, 'content', 'parts', 0, 'text')
        decision_json = JSON.parse(json_text.to_s)
        extract_api_probabilities(decision_json, options, source: "Gemini Decision API (#{model_name})")
      else
        fallback_from_http_error(prompt, options, step, response.code)
      end
    end

    def post_json(uri, payload, headers: {})
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = (uri.scheme == 'https')
      http.open_timeout = DEFAULT_TIMEOUT_SEC
      http.read_timeout = DEFAULT_TIMEOUT_SEC

      request = Net::HTTP::Post.new(uri.request_uri)
      request['Content-Type'] = 'application/json'
      headers.each { |k, v| request[k] = v }
      request.body = JSON.generate(payload)

      http.request(request)
    end

    def instruction_for_step(step)
      case step
      when :problem
        'Kullanıcının niyetine göre iyileştirilecek temel yazılım mühendisliği problemini seç.'
      when :contradiction
        'Bu problemi çözerken TRIZ çelişkisi gereği en çok bozulacak / negatif etkilenecek parametreyi seç.'
      when :solution
        'Ortaya çıkan TRIZ çelişkisini aşmak için en uygun yazılım mühendisliği çözüm ilkesini seç.'
      else
        'Verilen adaylar arasından en uygun kararı ver.'
      end
    end

    def fallback_from_http_error(prompt, options, step, status_code)
      res = calibrated_system1_evaluation(prompt, options, step)
      DecisionResult.new(
        selected_key: res.selected_key,
        probabilities: res.probabilities,
        latency_ms: res.latency_ms,
        source: "Fallback Calibrated Engine (API #{status_code})",
        is_fail_closed: res.is_fail_closed
      )
    end

    def extract_api_probabilities(parsed, options, source:)
      # TypeSafe Jev /v1/systemone formatı: parsed.dig('answers', 'decision', 'probabilities')
      # Düz Decision API formatı: parsed['probabilities'] veya parsed['confidence_scores']
      raw_probs = parsed.dig('answers', 'decision', 'probabilities') ||
                  parsed['probabilities'] ||
                  parsed['confidence_scores'] ||
                  {}

      prob_list = options.map do |opt|
        k = opt.fetch(:key)
        val = raw_probs.fetch(k, 0.0).to_f
        { key: k, label: opt.fetch(:label), probability: val }
      end

      sorted = prob_list.sort_by { |item| -item[:probability] }
      top = sorted.first || { key: 'other_none', probability: 0.0 }
      fail_closed = top[:probability] < FAIL_CLOSED_CONFIDENCE_THRESHOLD || top[:key] == 'other_none'

      DecisionResult.new(
        selected_key: top[:key],
        probabilities: sorted,
        latency_ms: parsed['latency_ms']&.to_f,
        source: source,
        is_fail_closed: fail_closed
      )
    end

    # Yerel Kalibre System 1 Karar Motoru
    # LLM serbest metin üretimi yerine anlambilim ağırlık vektörleriyle
    # önceden tanımlı aday kümesi üzerinde kalibre olasılık dağılımı üretir.
    def calibrated_system1_evaluation(prompt, options, step)
      downcased_prompt = prompt.to_s.downcase

      weights = calculate_candidate_weights(downcased_prompt, options, step)
      probabilities = normalize_to_probabilities(weights, options)

      sorted = probabilities.sort_by { |p| -p[:probability] }
      top_candidate = sorted.first || { key: 'other_none', probability: 0.0 }

      fail_closed = top_candidate[:probability] < FAIL_CLOSED_CONFIDENCE_THRESHOLD || top_candidate[:key] == 'other_none'

      DecisionResult.new(
        selected_key: top_candidate[:key],
        probabilities: sorted,
        latency_ms: nil,
        source: 'TypeSafe Jev / Calibrated Decision Engine (Local Reflex)',
        is_fail_closed: fail_closed
      )
    end

    def calculate_candidate_weights(prompt, options, step)
      keyword_map = {
        'latency' => ['yavaş', 'gecikme', 'latency', 'yavaşlık', 'ms', 'throughput', 'rps', 'zaman', 'zaman aşımı'],
        'code_review' => ['kod inceleme', 'code review', 'darboğaz', 'pr', 'pull request', '10.000', 'teknik borç', 'kalite'],
        'memory_bloat' => ['bellek', 'ram', 'memory', 'şişme', 'sızıntı', 'bloat', 'tüketim', 'oom', 'oomkilled'],
        'distributed_consistency' => ['tutarsızlık', 'mikroservis', 'ağ', 'dağıtık', 'rpc', 'çökme', 'transaction'],
        'cognitive_load' => ['karmaşıklık', 'bilişsel', 'spaghetti', 'anlaşılmıyor', 'okunamıyor', 'kaos', 'soyutlama']
      }

      triz_correlations = {
        'latency' => {
          contradictions: { 'memory_cost' => 3.5, 'architecture_complexity' => 2.0, 'consistency_risk' => 1.8 },
          solutions: { 'caching' => 3.8, 'parallelization' => 2.2, 'async_queues' => 2.0, 'read_replicas' => 1.5 }
        },
        'code_review' => {
          contradictions: { 'delivery_delay' => 3.5, 'developer_friction' => 2.2, 'ci_cost' => 1.8 },
          solutions: { 'tiered_verification' => 3.8, 'micro_prs' => 2.4, 'ai_review_assist' => 2.0 }
        },
        'memory_bloat' => {
          contradictions: { 'cpu_latency' => 3.5, 'throughput_drop' => 2.0, 'code_readability' => 1.5 },
          solutions: { 'streaming_processing' => 3.8, 'object_pooling' => 2.2, 'offload_storage' => 1.8 }
        },
        'distributed_consistency' => {
          contradictions: { 'availability_drop' => 3.5, 'latency_spike' => 2.4, 'deadlock_risk' => 1.8 },
          solutions: { 'saga_pattern' => 3.6, 'eventual_consistency' => 2.8, 'outbox_pattern' => 2.0 }
        },
        'cognitive_load' => {
          contradictions: { 'rigidity' => 3.2, 'abstraction_leak' => 2.2, 'runtime_overhead' => 1.8 },
          solutions: { 'modular_boundaries' => 3.6, 'convention_over_config' => 2.5, 'anti_corruption_layer' => 2.0 }
        }
      }

      detected_problem = keyword_map.keys.max_by do |prob_key|
        keywords = keyword_map.fetch(prob_key, [])
        keywords.count { |kw| prompt.include?(kw) }
      end

      detected_match_count = keyword_map.fetch(detected_problem, []).count { |kw| prompt.include?(kw) }

      # Anlamlı eşleşme yoksa fail-closed: other_none ağırlığını yükselt
      if detected_match_count.zero?
        return options.each_with_object({}) do |opt, hash|
          key = opt.fetch(:key)
          hash[key] = (key == 'other_none' ? 0.85 : 0.05)
        end
      end

      options.each_with_object({}) do |opt, hash|
        key = opt.fetch(:key)
        if key == 'other_none'
          hash[key] = 0.05
          next
        end

        score = 0.20

        if step == :problem
          kw_count = keyword_map.fetch(key, []).count { |kw| prompt.include?(kw) }
          score += (kw_count * 2.5)
        elsif step == :contradiction
          corr = triz_correlations.dig(detected_problem, :contradictions, key) || 0.0
          score += (corr * 2.2)
        elsif step == :solution
          corr = triz_correlations.dig(detected_problem, :solutions, key) || 0.0
          score += (corr * 2.2)
        end

        hash[key] = score
      end
    end

    def normalize_to_probabilities(weights, options)
      total_weight = weights.values.sum
      total_weight = 1.0 if total_weight <= 0.0

      options.map do |opt|
        k = opt.fetch(:key)
        w = weights.fetch(k, 0.0)
        prob = (w / total_weight).round(4)
        { key: k, label: opt.fetch(:label), probability: prob }
      end
    end

    def fallback_with_error(options, error)
      equal_prob = (1.0 / [options.size, 1].max).round(4)
      probs = options.map do |opt|
        { key: opt.fetch(:key), label: opt.fetch(:label), probability: equal_prob }
      end

      DecisionResult.new(
        selected_key: 'other_none',
        probabilities: probs,
        latency_ms: nil,
        source: "Fail-Closed Engine (Error: #{error.message[0..30]})",
        is_fail_closed: true
      )
    end
  end
end
