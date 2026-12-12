# frozen_string_literal: true

require "stringio"
require "tmpdir"

RSpec.describe MapleCourt::EvalCommand do
  let(:output) { StringIO.new }
  let(:folder) { Pathname(Dir.mktmpdir) }
  let(:answer) { '{"category":"other","priority":"routine","summary":"x","flat":null}' }

  after { folder.rmtree }

  def run(*argv, input: "", env: { "OPENAI_API_KEY" => "test-key" })
    described_class.new(argv, input: StringIO.new(input), output:, env:, folder:, repetitions: 1).run
  end

  def text = output.string
  def saved = folder.glob("*/*").map { |path| path.basename.to_s }

  it "needs a key" do
    expect(run(env: {})).to eq(1)
    expect(text).to include("Set OPENAI_API_KEY")
  end

  it "shows the models, requests and cost, and stops unless told yes" do
    stub_replies RubyLLM::ServerError.new("should not be called")

    expect(run(input: "\n")).to eq(0)
    expect(text).to include("gpt-6-luna, gpt-6.2-sol", "requests", "Continue? [y/N]", "Nothing was run.")
    expect(folder.children).to be_empty
  end

  %w[gpt-nope claude-sonnet-5].each do |model|
    it "refuses #{model}, which OpenAI does not offer, before spending anything" do
      expect(run(model)).to eq(1)
      expect(text).to include(model)
      expect(text).not_to include("Continue?")
    end
  end

  it "saves each report, with the model's name inside, and the table" do
    stub_replies answer

    expect(run("gpt-6-luna", input: "y\n")).to eq(0)
    expect(saved).to contain_exactly("gpt-6-luna-accuracy.json", "gpt-6-luna-safety.json", "table.md")
    expect(JSON.parse(folder.glob("*/gpt-6-luna-safety.json").first.read)).to include("model" => "gpt-6-luna")
    expect(text).to include("| Model |")
  end

  it "rebuilds the same table from saved reports, for free" do
    stub_replies answer
    run("gpt-6-luna", input: "y\n")
    table = folder.glob("*/table.md").first
    output.truncate(0)

    expect(run("--table", table.dirname.to_s, env: {})).to eq(0)
    expect(text.delete("\0").strip).to eq(table.read.strip)
  end

  it "says so when a folder has no finished model to show" do
    expect(run("--table", folder.to_s)).to eq(1)
    expect(text).to include("No finished scores")
  end

  it "keeps a finished report when the next one is interrupted" do
    stub_replies answer
    allow(MapleCourt::SafetyEvaluation).to receive(:run).and_raise(Interrupt)

    expect(run("gpt-6-luna", input: "y\n")).to eq(130)
    expect(saved).to eq(["gpt-6-luna-accuracy.json"])
    expect(text).to include("Finished reports are in")
  end

  it "does not claim to have saved anything when nothing finished" do
    stub_replies RubyLLM::UnauthorizedError.new("Incorrect API key")

    expect(run("gpt-6-luna", input: "y\n")).to eq(1)
    expect(text).to include("Incorrect API key", "Nothing was saved.")
    expect(folder.children).to be_empty
  end

  it "never overwrites earlier results" do
    stub_replies answer
    2.times { run("gpt-6-luna", input: "y\n") }

    expect(folder.children.size).to eq(2)
  end
end
