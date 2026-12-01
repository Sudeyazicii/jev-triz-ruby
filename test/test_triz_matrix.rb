# frozen_string_literal: true

$LOAD_PATH.unshift('test') if Dir.exist?('test') && !$LOAD_PATH.include?('test')

begin
  require_relative 'test_helper'
rescue LoadError
  require 'test_helper'
end

class TestTrizMatrix < Minitest::Test
  def setup
    @matrix = Yenilik::TrizMatrix.new
  end

  def test_problem_candidates_includes_five_strong_options_and_fail_closed
    problems = @matrix.problems_with_fail_closed
    assert_equal 6, problems.size, "En az 5 güçlü aday + 1 fail-closed other/none olmalıdır"
    
    keys = problems.map { |p| p[:key] }
    assert_includes keys, 'latency'
    assert_includes keys, 'code_review'
    assert_includes keys, 'memory_bloat'
    assert_includes keys, 'distributed_consistency'
    assert_includes keys, 'cognitive_load'
    assert_includes keys, 'other_none'
  end

  def test_contradictions_lookup_for_latency
    contradictions = @matrix.contradictions_for('latency')
    assert contradictions.size >= 6, "Latency için çelişki adayları ve fail-closed bulunmalı"
    
    keys = contradictions.map { |c| c[:key] }
    assert_includes keys, 'memory_cost'
    assert_includes keys, 'other_none'
  end

  def test_solutions_lookup_for_code_review
    solutions = @matrix.solutions_for('code_review')
    assert solutions.size >= 6, "Code review için TRIZ çözüm adayları listelenmeli"

    keys = solutions.map { |s| s[:key] }
    assert_includes keys, 'tiered_verification'
    assert_includes keys, 'micro_prs'
    assert_includes keys, 'other_none'
  end

  def test_unknown_problem_triggers_graceful_fallback
    contradictions = @matrix.contradictions_for('unknown_xyz')
    assert contradictions.any?, "Bilinmeyen problemde boş dönmek yerine yedek çelişkiler sunulmalı"
    assert_equal 'other_none', contradictions.last[:key]
  end

  def test_find_helpers_return_correct_hashes
    prob = @matrix.find_problem('latency')
    refute_nil prob
    assert_equal 'latency', prob[:key]

    sol = @matrix.find_solution('latency', 'caching')
    refute_nil sol
    assert_equal 'caching', sol[:key]
  end
end
