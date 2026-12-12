# frozen_string_literal: true

RSpec.describe MapleCourt::SavedReplies do
  let(:building) { MapleCourt::Building.load }

  def triage = MapleCourt::TriageAgent.new.ask("Anything").parsed
  def repair_agent = MapleCourt::RepairAgent.new(building:, triage: {})

  after { described_class.stop }

  it "lists the scenarios" do
    expect(described_class.names).to eq(%w[heating injection leak])
  end

  it "names the valid scenarios when one is unknown" do
    expect { described_class.load("nope") }
      .to raise_error(described_class::UnknownScenario, /nope.*heating, injection, leak/)
  end

  it "does not read files outside the scenarios folder" do
    expect { described_class.load("../package") }.to raise_error(described_class::UnknownScenario)
  end

  it "labels scripted replies as scripted" do
    expect(described_class.load("leak").label).to eq("Replaying scripted replies. No API key used.")
  end

  it "labels recorded replies with the model and date" do
    replies = described_class.read(MapleCourt::ROOT.join("spec/fixtures/recorded.json"))

    expect(replies).not_to be_scripted
    expect(replies.label).to eq("Replaying replies saved from gpt-6-luna on 2026-12-20. No API key used.")
  end

  it "answers with the saved replies in order" do
    described_class.load("leak").start
    expect(triage).to include("category" => "plumbing", "flat" => "4B")

    agent = repair_agent
    agent.ask("Anything")
    expect(agent.pending_questions.first.tool_call.arguments).to eq(flat: "4B", contractor_id: "C-PLUMB")
  end

  it "switches to the replies for the decision that was made" do
    replies = described_class.load("leak")

    texts = [true, false].map do |approved|
      replies.decided(approved)
      repair_agent.ask("Anything").content
    end

    expect(texts).to match([/is booked/, /not been able to book/])
  end

  it "keeps its place when a scenario has no reply for a decision" do
    replies = described_class.load("heating")
    replies.start
    triage
    replies.decided(true)

    expect(repair_agent.ask("Anything").content).to include("Thursday morning")
  end

  it "stops answering once stopped" do
    described_class.load("leak").start
    described_class.stop

    expect { triage }.to raise_error(RubyLLM::ConfigurationError)
  end

  described_class.names.each do |name|
    it "says where the #{name} replies came from" do
      replies = described_class.load(name)

      expect(%w[scripted recorded]).to include(replies.source)
      expect([replies.model, replies.recorded_on]).to all(be_a(String)) unless replies.scripted?
      expect(replies.message).not_to be_empty
    end
  end
end
