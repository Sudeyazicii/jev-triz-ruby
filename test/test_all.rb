# frozen_string_literal: true

begin
  require_relative 'test_helper'
rescue LoadError
  require 'test_helper'
end

begin
  require_relative 'test_triz_matrix'
rescue LoadError
  require 'test_triz_matrix'
end

begin
  require_relative 'test_decision_client'
rescue LoadError
  require 'test_decision_client'
end

begin
  require_relative 'test_scorecard'
rescue LoadError
  require 'test_scorecard'
end
