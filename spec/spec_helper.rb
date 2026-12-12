# frozen_string_literal: true

# No spec may reach a real model, so remove the key before anything loads.
ENV.delete("OPENAI_API_KEY")

require "maple_court"
require "ruby_llm/test_helper"

RSpec.configure do |config|
  config.include RubyLLM::TestHelper
  config.disable_monkey_patching!
  config.order = :random
end
