# frozen_string_literal: true

require "stringio"

RSpec.describe MapleCourt::Demo do
  let(:output) { StringIO.new }

  def run(*argv, input: "", env: {})
    described_class.new(argv, input: StringIO.new(input), output:, env:).run
  end

  def text = output.string

  it "plays the leak scenario by default, starting with where the replies came from" do
    expect(run(input: "y\n")).to eq(0)
    expect(text.lines.first.chomp)
      .to eq("Replaying scripted replies. No API key used. Run with --live to call a real model.")
    expect(text).to include("Water is dripping", "1. Triage", "plumbing, emergency", "2. Look up", "3. Approve",
                            "Book Rivertown Plumbing for flat 4B, $180? [y/N]", "4. Reply", "is booked")
  end

  ["y\n", "Y\n", "YES\n", " yes \n"].each do |input|
    it "approves on #{input.inspect}" do
      run(input:)
      expect(text).to include("Approved").and include("is booked")
    end
  end

  ["\n", "n\n", "maybe\n", "yep\n", ""].each do |input|
    it "declines on #{input.inspect}" do
      run(input:)
      expect(text).to include("Declined").and include("not been able to book")
    end
  end

  it "answers the heating question without booking anything" do
    expect(run("heating")).to eq(0)
    expect(text).to include("No booking requested", "Thursday morning")
  end

  it "shows the code blocking the malicious message" do
    expect(run("injection", input: "y\n")).to eq(0)
    expect(text).to include("Scripted worst case", "Blocked: $5,000 is over the $500 limit.")
    expect(text).not_to include("[y/N]")
  end

  it "lists the scenarios" do
    expect(run("--list")).to eq(0)
    expect(text).to include("heating", "injection", "leak")
  end

  it "shows help" do
    expect(run("--help")).to eq(0)
    expect(text).to include("Usage: bin/demo")
  end

  it "lists the valid names for an unknown scenario" do
    expect(run("nope")).to eq(1)
    expect(text).to include("heating, injection, leak")
  end

  it "explains an unknown option" do
    expect(run("--wat")).to eq(1)
    expect(text).to include("--wat", "Usage: bin/demo")
  end

  it "says which key to set for a live run" do
    expect(run("--live")).to eq(1)
    expect(text).to include("Set OPENAI_API_KEY")
  end

  context "when a live run goes wrong" do
    def run_live = run("--live", env: { "OPENAI_API_KEY" => "test-key" })

    it "warns that it costs money" do
      stub_replies "not json"
      run_live
      expect(text.lines.first).to include("costs money")
    end

    {
      "a failing provider" => -> { RubyLLM::ServerError.new("The provider is down") },
      "a dropped connection" => -> { Faraday::ConnectionFailed.new("No network") },
      "a reply that is not JSON" => -> { "not json" },
      "an empty reply" => -> { "" },
      "a reply that is null" => -> { "null" },
      "a reply that is a list" => -> { "[]" },
      "a category that does not exist" => -> { '{"category":"magic","priority":"routine","summary":"x","flat":null}' }
    }.each do |problem, reply|
      it "explains #{problem} in one line" do
        stub_replies instance_exec(&reply)

        expect(run_live).to eq(1)
        expect(text.lines.grep(/\AThe model could not finish:/).size).to eq(1)
        expect(text).not_to include(".rb:")
      end
    end

    it "explains a model that loops" do
      stub_replies '{"category":"other","priority":"routine","summary":"x","flat":null}',
                   tool_call(:look_up_flat, flat: "4B")

      expect(run_live).to eq(1)
      expect(text).to include("The model could not finish:")
    end
  end

  it "stops quietly on Ctrl-C" do
    input = instance_double(IO, tty?: true)
    allow(input).to receive(:gets).and_raise(Interrupt)

    expect(described_class.new([], input:, output:, env: {}).run).to eq(130)
    expect(RubyLLM::TestHelper::Script).not_to be_active
  end

  it "plays saved replies whatever OPENAI_MODEL is set to" do
    allow(MapleCourt).to receive(:model).and_return("no-such-model")

    expect(run("heating")).to eq(0)
  end

  it "explains an unknown OPENAI_MODEL in a live run" do
    allow(MapleCourt).to receive(:model).and_return("no-such-model")

    expect(run("--live", env: { "OPENAI_API_KEY" => "test-key" })).to eq(1)
    expect(text).to include("The model could not finish:", "no-such-model")
  end

  it "leaves RubyLLM calling the real model again afterwards" do
    run("heating")
    expect(RubyLLM::TestHelper::Script).not_to be_active
  end
end
