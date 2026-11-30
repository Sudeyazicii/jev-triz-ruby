#!/usr/bin/env ruby
# frozen_string_literal: true

$LOAD_PATH.unshift(File.expand_path('lib', __dir__))

require 'cli_runner'

if __FILE__ == $PROGRAM_NAME
  runner = Yenilik::CliRunner.new
  runner.run
end
