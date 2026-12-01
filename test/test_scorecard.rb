# frozen_string_literal: true

$LOAD_PATH.unshift('test') if Dir.exist?('test') && !$LOAD_PATH.include?('test')

begin
  require_relative 'test_helper'
rescue LoadError
  require 'test_helper'
end

class TestScorecard < Minitest::Test
  def setup
    @scorecard = Yenilik::Scorecard.new
  end

  def test_perfect_match_yields_zero_penalty_and_full_score
    mock_model_result = Yenilik::DecisionResult.new(
      selected_key: 'latency',
      probabilities: [
        { key: 'latency', label: 'Latency', probability: 0.80 },
        { key: 'memory', label: 'Memory', probability: 0.15 },
        { key: 'other_none', label: 'Other', probability: 0.05 }
      ],
      latency_ms: 120.0,
      source: 'Test System 1',
      is_fail_closed: false
    )

    step = @scorecard.record_step(
      step_name: 'Problem',
      user_key: 'latency',
      user_label: 'Latency',
      model_result: mock_model_result
    )

    assert_equal 0, step.penalty_points
    assert_equal 100, step.score_earned
    assert_equal 0, @scorecard.total_penalty
    assert_equal 100, @scorecard.total_score
  end

  def test_second_choice_yields_two_penalty_points
    mock_model_result = Yenilik::DecisionResult.new(
      selected_key: 'caching',
      probabilities: [
        { key: 'caching', label: 'Önbellekleme', probability: 0.70 },
        { key: 'parallelization', label: 'Paralelleştirme', probability: 0.20 },
        { key: 'other_none', label: 'Other', probability: 0.10 }
      ],
      latency_ms: 110.0,
      source: 'Test System 1',
      is_fail_closed: false
    )

    step = @scorecard.record_step(
      step_name: 'TRIZ Çözüm',
      user_key: 'parallelization',
      user_label: 'Paralelleştirme',
      model_result: mock_model_result
    )

    assert_equal 2, step.penalty_points
    assert_equal 75, step.score_earned
    assert_equal 2, @scorecard.total_penalty
  end

  def test_third_and_lower_choices_accumulate_penalties
    mock_model_result = Yenilik::DecisionResult.new(
      selected_key: 'opt_1',
      probabilities: [
        { key: 'opt_1', label: 'Opt 1', probability: 0.50 },
        { key: 'opt_2', label: 'Opt 2', probability: 0.25 },
        { key: 'opt_3', label: 'Opt 3', probability: 0.15 },
        { key: 'opt_4', label: 'Opt 4', probability: 0.10 }
      ],
      latency_ms: 130.0,
      source: 'Test System 1',
      is_fail_closed: false
    )

    # 3. aday (index 2) -> 4 ceza puanı
    step3 = @scorecard.record_step(
      step_name: 'Step A',
      user_key: 'opt_3',
      user_label: 'Opt 3',
      model_result: mock_model_result
    )
    assert_equal 4, step3.penalty_points

    # 4. aday (index 3) -> 6 ceza puanı
    step4 = @scorecard.record_step(
      step_name: 'Step B',
      user_key: 'opt_4',
      user_label: 'Opt 4',
      model_result: mock_model_result
    )
    assert_equal 6, step4.penalty_points

    assert_equal 10, @scorecard.total_penalty
  end

  def test_speedup_calculation_compares_with_generative_llm
    mock_res = Yenilik::DecisionResult.new(
      selected_key: 'latency',
      probabilities: [{ key: 'latency', label: 'Latency', probability: 0.9 }],
      latency_ms: 150.0,
      source: 'Test',
      is_fail_closed: false
    )

    @scorecard.record_step(
      step_name: 'Step 1',
      user_key: 'latency',
      user_label: 'Latency',
      model_result: mock_res
    )

    avg = @scorecard.average_latency_ms
    assert_equal 150.0, avg

    speedup = @scorecard.speedup_multiplier
    # 7500 / 150 = 50.0
    assert_equal 50.0, speedup
  end

  def test_badge_and_rank_thresholds
    # 0 ceza -> Grandmaster
    assert_includes @scorecard.badge_and_rank[:rank], 'Büyük Ustası'

    # 2 ceza -> Principal Architect
    @scorecard.instance_variable_set(:@total_penalty, 2)
    assert_includes @scorecard.badge_and_rank[:rank], 'Baş Sistem Mimarı'

    # 6 ceza -> Senior Engineer
    @scorecard.instance_variable_set(:@total_penalty, 6)
    assert_includes @scorecard.badge_and_rank[:rank], 'Kıdemli Yazılım Mühendisi'

    # 12 ceza -> Junior
    @scorecard.instance_variable_set(:@total_penalty, 12)
    assert_includes @scorecard.badge_and_rank[:rank], 'Junior Debugger'
  end

  def test_render_terminal_scorecard_produces_table_text
    mock_res = Yenilik::DecisionResult.new(
      selected_key: 'caching',
      probabilities: [
        { key: 'caching', label: 'Önbellekleme', probability: 0.80 },
        { key: 'parallel', label: 'Paralelleştirme', probability: 0.15 }
      ],
      latency_ms: 125.0,
      source: 'TypeSafe Jev Decision API',
      is_fail_closed: false
    )

    @scorecard.record_step(
      step_name: 'TRIZ Çözüm',
      user_key: 'parallel',
      user_label: 'Paralelleştirme',
      model_result: mock_res
    )

    rendered = @scorecard.render_terminal_scorecard('Yavaş API')
    assert_includes rendered, 'YAZILIM MÜHENDİSLİĞİ TRIZ KARNESİ'
    assert_includes rendered, 'Önbellekleme'
    assert_includes rendered, 'Paralelleştirme'
    assert_includes rendered, 'HIZ VE PERFORMANS KARŞILAŞTIRMASI'
    assert_includes rendered, 'DAHA HIZLI'
  end
end
