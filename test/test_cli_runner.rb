# frozen_string_literal: true

require 'stringio'

$LOAD_PATH.unshift('test') if Dir.exist?('test') && !$LOAD_PATH.include?('test')

begin
  require_relative 'test_helper'
rescue LoadError
  require 'test_helper'
end

class TestCliRunner < Minitest::Test
  def test_full_four_step_flow_and_multi_round_support
    # Tur 1: Senaryo 1 -> 1, 1, 3 -> Devam ('e')
    # Tur 2: Özel Niyet ('0') -> 'Anlamsız zzzz test' -> 6, 6, 6 -> Çıkış ('h')
    simulated_input = StringIO.new("1\n1\n1\n3\ne\n0\nzzzz alakasız girdi\n6\n6\n6\nh\n")
    captured_output = StringIO.new

    client = Yenilik::DecisionClient.new(api_key: nil, gemini_api_key: nil)
    runner = Yenilik::CliRunner.new(
      matrix: Yenilik::TrizMatrix.new,
      client: client,
      input_io: simulated_input,
      output_io: captured_output
    )

    runner.run
    out = captured_output.string

    assert_includes out, '[ADIM 1]'
    assert_includes out, '[ADIM 2]'
    assert_includes out, '[ADIM 3A]'
    assert_includes out, '[ADIM 3B]'
    assert_includes out, 'YAZILIM MÜHENDİSLİĞİ TRIZ KARNESİ'
    assert_includes out, 'DAHA HIZLI'
    assert_includes out, 'Baş Sistem Mimarı'
    assert_includes out, 'Fail-Closed Koruması'
    assert_includes out, 'Yenilik Algoritması sonlandırıldı'
  end
end
