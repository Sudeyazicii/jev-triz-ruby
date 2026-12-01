#!/usr/bin/env ruby
# frozen_string_literal: true

$LOAD_PATH.unshift('lib') if Dir.exist?('lib') && !$LOAD_PATH.include?('lib')
lib_dir = File.expand_path('lib', __dir__)
$LOAD_PATH.unshift(lib_dir) if Dir.exist?(lib_dir) && !$LOAD_PATH.include?(lib_dir)

require 'cli_runner'

if __FILE__ == $PROGRAM_NAME
  runner = Yenilik::CliRunner.new
  runner.run
end
