# frozen_string_literal: true

begin
  require_relative 'test_helper'
rescue LoadError
  require 'test_helper'
end

class TestDecisionClient < Minitest::Test
  def setup
    @client = Yenilik::DecisionClient.new(api_key: nil)
    @matrix = Yenilik::TrizMatrix.new
  end

  def test_live_api_configured_without_key_is_false
    refute @client.live_api_configured?
  end

  def test_calibrated_decision_produces_normalized_probabilities
    options = @matrix.problems_with_fail_closed
    result = @client.decide(prompt: 'Uygulamam aşırı yavaş ve yanıt süreleri çok yüksek', options: options, step: :problem)

    assert_instance_of Yenilik::DecisionResult, result
    assert_equal 'latency', result.selected_key, "Performans/yavaşlık promptu latency problemine odaklanmalı"

    probs = result.probabilities
    assert_equal options.size, probs.size

    total_prob = probs.sum { |p| p[:probability] }
    assert_in_delta 1.0, total_prob, 0.05, "Kalibre olasılıklar toplamı ~1.0 olmalıdır"

    # Olasılıkların azalan sırada dizildiğini doğrula
    sorted_probs = probs.map { |p| p[:probability] }
    assert_equal sorted_probs.sort.reverse, sorted_probs
  end

  def test_code_review_prompt_selects_code_review_and_caching
    options = @matrix.problems_with_fail_closed
    result = @client.decide(
      prompt: 'AI ile günde 10.000 satır kod üretiyoruz, code review ve PR incelemeleri darboğaz oldu',
      options: options,
      step: :problem
    )

    assert_equal 'code_review', result.selected_key
    refute result.is_fail_closed
  end

  def test_latency_measurement_is_realistic_system_one_time
    options = @matrix.problems_with_fail_closed
    result = @client.decide(prompt: 'test prompt', options: options, step: :problem)

    assert result.latency_ms > 0.0
    assert result.latency_ms < 1000.0, "System 1 kararı 1 saniyenin çok altında (~100-250ms) olmalıdır"
  end

  def test_fail_closed_on_nonsense_prompt
    nonsense_options = [
      { key: 'alpha', label: 'Alpha' },
      { key: 'beta', label: 'Beta' },
      { key: 'other_none', label: 'Other/None' }
    ]
    # Her seçeneğin çok düşük kaldığı senaryo
    result = @client.decide(prompt: 'zzzz qwerty uiop 123456789', options: nonsense_options, step: :problem)
    assert result.is_fail_closed, "Anlamsız girdide fail-closed koruması devreye girmelidir"
  end

  def test_stubbed_live_api_response_parsing
    client = Yenilik::DecisionClient.new(api_key: 'test_secret_key', endpoint: 'http://localhost/mock')
    
    mock_payload = {
      'probabilities' => { 'latency' => 0.85, 'code_review' => 0.10, 'other_none' => 0.05 },
      'latency_ms' => 142.5
    }

    stub_response = Net::HTTPSuccess.new('1.1', '200', 'OK')
    stub_response.instance_variable_set(:@read, true)
    stub_response.define_singleton_method(:body) { JSON.generate(mock_payload) }

    Net::HTTP.stub(:new, ->(_host, _port) {
      http_stub = Object.new
      http_stub.define_singleton_method(:use_ssl=) { |_| }
      http_stub.define_singleton_method(:open_timeout=) { |_| }
      http_stub.define_singleton_method(:read_timeout=) { |_| }
      http_stub.define_singleton_method(:request) { |_req| stub_response }
      http_stub
    }) do
      options = [
        { key: 'latency', label: 'Latency' },
        { key: 'code_review', label: 'Code Review' },
        { key: 'other_none', label: 'Other' }
      ]
      res = client.decide(prompt: 'yavaş sistem', options: options, step: :problem)
      assert_equal 'latency', res.selected_key
      assert_equal 142.5, res.latency_ms
      assert_equal 'TypeSafe Jev API (Live)', res.source
    end
  end
end
