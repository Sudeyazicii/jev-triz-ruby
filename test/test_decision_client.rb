# frozen_string_literal: true

$LOAD_PATH.unshift('test') if Dir.exist?('test') && !$LOAD_PATH.include?('test')

begin
  require_relative 'test_helper'
rescue LoadError
  require 'test_helper'
end

class TestDecisionClient < Minitest::Test
  def setup
    @client = Yenilik::DecisionClient.new(api_key: nil, gemini_api_key: nil)
    @matrix = Yenilik::TrizMatrix.new
  end

  def test_live_api_configured_without_key_is_false
    # ENV'de anahtar varsa izole etmek için doğrudan boş değer testi yerine yeni client kontrolü
    refute @client.live_api_configured? unless ENV['JEV_API_KEY'] || ENV['DECISION_API_KEY'] || ENV['GEMINI_API_KEY']
  end

  def test_calibrated_decision_produces_normalized_probabilities
    options = @matrix.problems_with_fail_closed
    result = @client.decide(prompt: 'Uygulamam aşırı yavaş ve yanıt süreleri çok yüksek', options: options, step: :problem)

    assert_instance_of Yenilik::DecisionResult, result
    assert_equal 'latency', result.selected_key, 'Performans/yavaşlık promptu latency problemine odaklanmalı'

    probs = result.probabilities
    assert_equal options.size, probs.size

    total_prob = probs.sum { |p| p[:probability] }
    assert_in_delta 1.0, total_prob, 0.05, 'Kalibre olasılıklar toplamı ~1.0 olmalıdır'

    sorted_probs = probs.map { |p| p[:probability] }
    assert_equal sorted_probs.sort.reverse, sorted_probs
  end

  def test_code_review_prompt_selects_code_review
    options = @matrix.problems_with_fail_closed
    result = @client.decide(
      prompt: 'AI ile günde 10.000 satır kod üretiyoruz, code review ve PR incelemeleri darboğaz oldu',
      options: options,
      step: :problem
    )

    assert_equal 'code_review', result.selected_key
    refute result.is_fail_closed
  end

  def test_latency_measurement_is_real_sub_second_system_one_time
    options = @matrix.problems_with_fail_closed
    result = @client.decide(prompt: 'Uygulamam çok yavaş', options: options, step: :problem)

    assert result.latency_ms > 0.0
    assert result.latency_ms < 1000.0, 'System 1 kararı 1 saniyenin çok altında olmalıdır'
  end

  def test_fail_closed_on_nonsense_prompt
    nonsense_options = [
      { key: 'alpha', label: 'Alpha' },
      { key: 'beta', label: 'Beta' },
      { key: 'other_none', label: 'Other/None' }
    ]
    result = @client.decide(prompt: 'zzzz qwerty uiop 123456789', options: nonsense_options, step: :problem)
    assert result.is_fail_closed, 'Anlamsız girdide fail-closed koruması devreye girmelidir'
    assert_equal 'other_none', result.selected_key
  end

  def test_stubbed_typesafe_jev_systemone_api_response
    client = Yenilik::DecisionClient.new(api_key: 'test_jev_key', endpoint: 'http://localhost/v1/systemone')

    mock_payload = {
      'model' => 'jev-latest',
      'answers' => {
        'decision' => {
          'type' => 'choice',
          'choice' => 'latency',
          'probabilities' => { 'latency' => 0.85, 'code_review' => 0.10, 'other_none' => 0.05 }
        }
      },
      'latency_ms' => 142.5
    }

    captured_body = nil
    stub_response = Net::HTTPSuccess.new('1.1', '200', 'OK')
    stub_response.instance_variable_set(:@read, true)
    stub_response.define_singleton_method(:body) { JSON.generate(mock_payload) }

    Net::HTTP.stub(:new, ->(_host, _port) {
      http_stub = Object.new
      http_stub.define_singleton_method(:use_ssl=) { |_| }
      http_stub.define_singleton_method(:open_timeout=) { |_| }
      http_stub.define_singleton_method(:read_timeout=) { |_| }
      http_stub.define_singleton_method(:request) do |req|
        captured_body = JSON.parse(req.body)
        stub_response
      end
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
      assert_equal 'choice', captured_body.dig('questions', 'decision', 'type')
      assert_equal 'Latency', captured_body.dig('questions', 'decision', 'criteria', 'latency')
    end
  end

  def test_stubbed_gemini_decision_api_response
    client = Yenilik::DecisionClient.new(api_key: nil, gemini_api_key: 'test_gemini_key')

    inner_json = JSON.generate({
      'selected_key' => 'code_review',
      'probabilities' => { 'latency' => 0.10, 'code_review' => 0.82, 'other_none' => 0.08 }
    })
    mock_payload = {
      'candidates' => [
        { 'content' => { 'parts' => [{ 'text' => inner_json }] } }
      ]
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
      res = client.decide(prompt: 'code review tıkanıyor', options: options, step: :problem)
      assert_equal 'code_review', res.selected_key
      assert_includes res.source, 'Gemini Decision API'
      assert res.latency_ms > 0.0
    end
  end

  def test_http_500_falls_back_gracefully_to_calibrated_engine
    client = Yenilik::DecisionClient.new(api_key: 'test_key', endpoint: 'http://localhost/v1/systemone')

    stub_response = Net::HTTPInternalServerError.new('1.1', '500', 'Internal Server Error')

    Net::HTTP.stub(:new, ->(_host, _port) {
      http_stub = Object.new
      http_stub.define_singleton_method(:use_ssl=) { |_| }
      http_stub.define_singleton_method(:open_timeout=) { |_| }
      http_stub.define_singleton_method(:read_timeout=) { |_| }
      http_stub.define_singleton_method(:request) { |_req| stub_response }
      http_stub
    }) do
      options = @matrix.problems_with_fail_closed
      res = client.decide(prompt: 'Uygulamam çok yavaş', options: options, step: :problem)
      assert_equal 'latency', res.selected_key
      assert_includes res.source, 'API 500'
    end
  end
end
