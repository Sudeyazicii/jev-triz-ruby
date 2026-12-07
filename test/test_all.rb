# frozen_string_literal: true

$LOAD_PATH.unshift('test') if Dir.exist?('test') && !$LOAD_PATH.include?('test')
$LOAD_PATH.unshift('lib') if Dir.exist?('lib') && !$LOAD_PATH.include?('lib')

require 'test_helper'
require 'test_veri_yukleme'
require 'test_jev_ayristirma'
require 'test_kayit_simulatoru'
require 'test_oyun_turu'
