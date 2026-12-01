# frozen_string_literal: true

$LOAD_PATH.unshift('test') if Dir.exist?('test') && !$LOAD_PATH.include?('test')
$LOAD_PATH.unshift('lib') if Dir.exist?('lib') && !$LOAD_PATH.include?('lib')

require 'test_helper'
require 'test_triz_matrix'
require 'test_decision_client'
require 'test_scorecard'
require 'test_cli_runner'
