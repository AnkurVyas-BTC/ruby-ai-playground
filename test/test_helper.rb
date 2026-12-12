# frozen_string_literal: true

# No test may depend on the shell it runs in.
ENV.delete("OPENAI_API_KEY")
ENV.delete("OPENAI_MODEL")

require "minitest/autorun"
require "stringio"
require "tmpdir"
require "maple_court"
require "ruby_llm/test_helper"
require "webmock/minitest"
require "support/openai_wire"

# No test may reach a real model.
WebMock.disable_net_connect!

class TestCase < Minitest::Test
  include RubyLLM::TestHelper

  # Names a test with a sentence, the way Rails does.
  def self.test(name, &)
    method = :"test_#{name.gsub(/\s+/, '_')}"
    raise ArgumentError, "Two tests are called #{name.inspect}" if method_defined?(method, false)

    define_method(method, &)
  end

  def assert_includes_all(text, *parts)
    parts.each { |part| assert_includes text, part }
  end

  # Ctrl-C that nobody handles would end the whole test run, without saying why.
  def handling_ctrl_c
    yield
  rescue Interrupt
    flunk "Ctrl-C was not handled"
  end
end
