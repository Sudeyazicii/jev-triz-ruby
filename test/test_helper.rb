# frozen_string_literal: true

lib_dir = File.expand_path('../lib', __dir__)
test_dir = File.expand_path(__dir__)
$LOAD_PATH.unshift(lib_dir) unless $LOAD_PATH.include?(lib_dir)
$LOAD_PATH.unshift(test_dir) unless $LOAD_PATH.include?(test_dir)

require 'minitest/autorun'
require 'triz_matrix'
require 'decision_client'
require 'scorecard'
require 'cli_runner'
