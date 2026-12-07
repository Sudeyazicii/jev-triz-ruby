# frozen_string_literal: true

$LOAD_PATH.unshift('lib') if Dir.exist?('lib') && !$LOAD_PATH.include?('lib')
$LOAD_PATH.unshift('test') if Dir.exist?('test') && !$LOAD_PATH.include?('test')

lib_dir = File.expand_path('../lib', __dir__)
test_dir = File.expand_path(__dir__)
$LOAD_PATH.unshift(lib_dir) if Dir.exist?(lib_dir) && !$LOAD_PATH.include?(lib_dir)
$LOAD_PATH.unshift(test_dir) if Dir.exist?(test_dir) && !$LOAD_PATH.include?(test_dir)

require 'minitest/autorun'
require 'stringio'
require 'modeller'
require 'jev_istemcisi'
require 'kayit_simulatoru'
require 'oyun_turu'

# Tarif 15: Ördek tiplemeli sahte model (JevIstemcisi ile aynı #sec arayüzü, ağ yok)
class SahteModel
  def initialize(yanit_veya_blok = nil, &blok)
    @yanit_veya_blok = blok || yanit_veya_blok
  end

  def karar_kaynagi
    'SahteModel (Ağsız Test)'
  end

  def sec(soru, secenekler, durum: nil)
    if @yanit_veya_blok.respond_to?(:call)
      @yanit_veya_blok.call(soru, secenekler, durum)
    else
      @yanit_veya_blok
    end
  end
end
