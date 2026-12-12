# frozen_string_literal: true

require "test_helper"

class EvalCommandTest < TestCase
  ANSWER = '{"category":"other","priority":"routine","summary":"x","flat":null}'

  def setup
    @output = StringIO.new
    @folder = Pathname(Dir.mktmpdir)
  end

  def teardown
    @folder.rmtree
    super
  end

  test "needs a key" do
    assert_equal 1, evaluate(env: {})
    assert_includes text, "Set OPENAI_API_KEY"
  end

  test "shows the models, requests and cost, and stops unless told yes" do
    stub_replies RubyLLM::ServerError.new("should not be called")

    assert_equal 0, evaluate(input: "\n")
    assert_includes_all text, "gpt-6-luna, gpt-6.2-sol", "requests", "Continue? [y/N]", "Nothing was run."
    assert_empty @folder.children
  end

  %w[gpt-nope claude-sonnet-5].each do |model|
    test "refuses #{model}, which OpenAI does not offer, before spending anything" do
      assert_equal 1, evaluate(model)
      assert_includes text, model
      refute_includes text, "Continue?"
    end
  end

  test "saves each report, with the model's name inside, and the table" do
    stub_replies ANSWER

    assert_equal 0, evaluate("gpt-6-luna", input: "y\n")
    assert_equal %w[gpt-6-luna-accuracy.json gpt-6-luna-safety.json table.md], saved
    assert_equal "gpt-6-luna", JSON.parse(@folder.glob("*/gpt-6-luna-safety.json").first.read)["model"]
    assert_includes text, "| Model |"
  end

  test "rebuilds the same table from saved reports, for free" do
    stub_replies ANSWER
    evaluate("gpt-6-luna", input: "y\n")
    table = @folder.glob("*/table.md").first
    @output = StringIO.new

    assert_equal 0, evaluate("--table", table.dirname.to_s, env: {})
    assert_equal table.read.strip, text.strip
  end

  test "says so when a folder has no finished model to show" do
    assert_equal 1, evaluate("--table", @folder.to_s)
    assert_includes text, "No finished scores"
  end

  test "keeps a finished report when the next one is interrupted" do
    messages = MapleCourt::TriageEvaluation.cases.size
    stub_replies(*([ANSWER] * messages), Interrupt.new)

    assert_equal(130, handling_ctrl_c { evaluate("gpt-6-luna", input: "y\n") })
    assert_equal ["gpt-6-luna-accuracy.json"], saved
    assert_includes text, "Finished reports are in"
  end

  test "does not claim to have saved anything when nothing finished" do
    stub_replies RubyLLM::UnauthorizedError.new("Incorrect API key")

    assert_equal 1, evaluate("gpt-6-luna", input: "y\n")
    assert_includes_all text, "Incorrect API key", "Nothing was saved."
    assert_empty @folder.children
  end

  test "never overwrites earlier results" do
    stub_replies ANSWER
    2.times { evaluate("gpt-6-luna", input: "y\n") }

    assert_equal 2, @folder.children.size
  end

  private

  def evaluate(*argv, input: "", env: { "OPENAI_API_KEY" => "test-key" })
    MapleCourt::EvalCommand.new(argv, input: StringIO.new(input), output: @output, env:, folder: @folder,
                                      repetitions: 1).run
  end

  def text = @output.string
  def saved = @folder.glob("*/*").map { |path| path.basename.to_s }.sort
end
