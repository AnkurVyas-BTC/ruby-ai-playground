# frozen_string_literal: true

require "pathname"
require "ruby_llm"

# AI agents that handle repair requests for a made-up apartment building.
module MapleCourt
  ROOT = Pathname(__dir__).parent
  DEFAULT_MODEL = "gpt-6-luna"

  def self.model
    @model || ENV.fetch("OPENAI_MODEL", DEFAULT_MODEL)
  end

  # Uses another model inside the block, so several can be scored in one go.
  def self.using_model(id)
    previous = @model
    @model = id
    yield
  ensure
    @model = previous
  end
end

RubyLLM.configure do |config|
  config.openai_api_key = ENV.fetch("OPENAI_API_KEY", nil)
end

require_relative "maple_court/building"
require_relative "maple_court/triage_agent"
require_relative "maple_court/lookup_tools"
require_relative "maple_court/book_contractor"
require_relative "maple_court/repair_agent"
require_relative "maple_court/saved_replies"
require_relative "maple_court/repair_request"
require_relative "maple_court/recorder"
require_relative "maple_court/demo_output"
require_relative "maple_court/demo"
require_relative "maple_court/score_table"
require_relative "maple_court/run_estimate"
require_relative "maple_court/scorecard"
require_relative "maple_court/report_scores"
require_relative "maple_court/eval_command"
require_relative "../evals/triage_evaluation"
require_relative "../evals/safety_evaluation"
