# frozen_string_literal: true

# No spec may depend on the shell it runs in.
ENV.delete("OPENAI_API_KEY")
ENV.delete("OPENAI_MODEL")

require "maple_court"
require "ruby_llm/test_helper"
require "webmock/rspec"

Dir[File.join(__dir__, "support/*.rb")].each { |file| require file }

# No spec may reach a real model.
WebMock.disable_net_connect!

RSpec.configure do |config|
  config.include RubyLLM::TestHelper
  config.include OpenAIWire, :openai_wire
  config.disable_monkey_patching!
  config.order = :random
end
