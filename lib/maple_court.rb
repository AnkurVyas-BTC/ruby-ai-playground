# frozen_string_literal: true

require "pathname"
require "ruby_llm"

# AI agents that handle repair requests for a made-up apartment building.
module MapleCourt
  ROOT = Pathname(__dir__).parent
  DEFAULT_MODEL = "gpt-6-luna"

  def self.model
    ENV.fetch("OPENAI_MODEL", DEFAULT_MODEL)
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
require_relative "maple_court/demo_output"
require_relative "maple_court/demo"
