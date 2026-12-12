# frozen_string_literal: true

require "stringio"
require "tmpdir"

RSpec.describe MapleCourt::EvalCommand do
  let(:output) { StringIO.new }
  let(:folder) { Pathname(Dir.mktmpdir) }

  after { folder.rmtree }

  def run(*argv, input: "", env: { "OPENAI_API_KEY" => "test-key" })
    described_class.new(argv, input: StringIO.new(input), output:, env:, folder:, repetitions: 1).run
  end

  def text = output.string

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

  it "refuses a model RubyLLM does not know, before spending anything" do
    expect(run("gpt-nope")).to eq(1)
    expect(text).to include("gpt-nope")
  end

  it "saves each report and the table" do
    stub_replies '{"category":"other","priority":"routine","summary":"x","flat":null}'

    expect(run("gpt-6-luna", input: "y\n")).to eq(0)
    saved = folder.join(Date.today.iso8601).children.map { |path| path.basename.to_s }
    expect(saved).to contain_exactly("gpt-6-luna-accuracy.json", "gpt-6-luna-safety.json", "table.md")
    expect(text).to include("| Model |")
  end

  it "keeps the first model's results when the second one is interrupted" do
    stub_replies '{"category":"other","priority":"routine","summary":"x","flat":null}'
    allow(MapleCourt::TriageEvaluation).to receive(:run).and_wrap_original do |original, **options|
      raise Interrupt if MapleCourt.model == "gpt-6.2-sol"

      original.call(**options)
    end

    expect(run(input: "y\n")).to eq(130)
    saved = folder.join(Date.today.iso8601).children.map { |path| path.basename.to_s }
    expect(saved).to contain_exactly("gpt-6-luna-accuracy.json", "gpt-6-luna-safety.json")
  end

  it "never overwrites earlier results, and says so before spending anything" do
    folder.join(Date.today.iso8601).mkpath

    expect(run(input: "y\n")).to eq(1)
    expect(text).to include("already exists")
    expect(text).not_to include("Continue?")
  end
end
