# frozen_string_literal: true

$LOAD_PATH.unshift('lib') if Dir.exist?('lib') && !$LOAD_PATH.include?('lib')
$LOAD_PATH.unshift('test') if Dir.exist?('test') && !$LOAD_PATH.include?('test')

lib_dir = File.expand_path('../lib', __dir__)
test_dir = File.expand_path(__dir__)
$LOAD_PATH.unshift(lib_dir) if Dir.exist?(lib_dir) && !$LOAD_PATH.include?(lib_dir)
$LOAD_PATH.unshift(test_dir) if Dir.exist?(test_dir) && !$LOAD_PATH.include?(test_dir)

require 'minitest/autorun'
require 'triz_matrix'
require 'decision_client'
require 'scorecard'
require 'cli_runner'
