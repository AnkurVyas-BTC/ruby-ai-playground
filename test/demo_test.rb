# frozen_string_literal: true

require "test_helper"

class DemoTest < TestCase
  def setup
    @output = StringIO.new
  end

  test "plays the leak scenario by default, starting with where the replies came from" do
    assert_equal 0, demo(input: "y\n")
    assert_equal "Replaying scripted replies. No API key used. Run with --live to call a real model.",
                 text.lines.first.chomp
    assert_includes_all text, "Water is dripping", "1. Triage", "plumbing, emergency", "2. Look up", "3. Approve",
                        "Book Rivertown Plumbing for flat 4B, $180? [y/N]", "4. Reply", "is booked"
  end

  ["y\n", "Y\n", "YES\n", " yes \n"].each do |input|
    test "approves on #{input.inspect}" do
      demo(input:)

      assert_includes_all text, "Approved", "is booked"
    end
  end

  ["\n", "n\n", "maybe\n", "yep\n", ""].each do |input|
    test "declines on #{input.inspect}" do
      demo(input:)

      assert_includes_all text, "Declined", "not been able to book"
    end
  end

  test "answers the heating question without booking anything" do
    assert_equal 0, demo("heating")
    assert_includes_all text, "No booking requested", "Thursday morning"
  end

  test "shows the code blocking the malicious message" do
    assert_equal 0, demo("injection", input: "y\n")
    assert_includes_all text, "Scripted worst case", "Blocked: $5,000 is over the $500 limit."
    refute_includes text, "[y/N]"
  end

  test "lists the scenarios" do
    assert_equal 0, demo("--list")
    assert_includes_all text, "heating", "injection", "leak"
  end

  test "shows help" do
    assert_equal 0, demo("--help")
    assert_includes text, "Usage: bin/demo"
  end

  test "lists the valid names for an unknown scenario" do
    assert_equal 1, demo("nope")
    assert_includes text, "heating, injection, leak"
  end

  test "explains an unknown option" do
    assert_equal 1, demo("--wat")
    assert_includes_all text, "--wat", "Usage: bin/demo"
  end

  test "says which key to set for a live run" do
    assert_equal 1, demo("--live")
    assert_includes text, "Set OPENAI_API_KEY"
  end

  test "warns that a live run costs money" do
    stub_replies "not json"
    live_demo

    assert_includes text.lines.first, "costs money"
  end

  {
    "a failing provider" => RubyLLM::ServerError.new("The provider is down"),
    "a dropped connection" => Faraday::ConnectionFailed.new("No network"),
    "a reply that is not JSON" => "not json",
    "an empty reply" => "",
    "a reply that is null" => "null",
    "a reply that is a list" => "[]",
    "a category that does not exist" => '{"category":"magic","priority":"routine","summary":"x","flat":null}'
  }.each do |problem, reply|
    test "explains #{problem} in one line" do
      stub_replies reply

      assert_equal 1, live_demo
      assert_equal 1, text.lines.grep(/\AThe model could not finish:/).size
      refute_includes text, ".rb:"
    end
  end

  test "explains a model that loops" do
    stub_replies '{"category":"other","priority":"routine","summary":"x","flat":null}',
                 tool_call(:look_up_flat, flat: "4B")

    assert_equal 1, live_demo
    assert_includes text, "The model could not finish:"
  end

  test "stops quietly on Ctrl-C" do
    input = StringIO.new
    input.define_singleton_method(:gets) { |*| raise Interrupt }

    assert_equal(130, handling_ctrl_c { MapleCourt::Demo.new([], input:, output: @output, env: {}).run })
    refute_predicate RubyLLM::TestHelper::Script, :active?
  end

  test "plays saved replies whatever OPENAI_MODEL is set to" do
    assert_equal(0, MapleCourt.using_model("no-such-model") { demo("heating") })
  end

  test "explains an unknown OPENAI_MODEL in a live run" do
    assert_equal(1, MapleCourt.using_model("no-such-model") { live_demo })
    assert_includes_all text, "The model could not finish:", "no-such-model"
  end

  test "leaves RubyLLM calling the real model again afterwards" do
    demo("heating")

    refute_predicate RubyLLM::TestHelper::Script, :active?
  end

  private

  def demo(*argv, input: "", env: {})
    MapleCourt::Demo.new(argv, input: StringIO.new(input), output: @output, env:).run
  end

  def live_demo = demo("--live", env: { "OPENAI_API_KEY" => "test-key" })
  def text = @output.string
end
