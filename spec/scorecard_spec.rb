# frozen_string_literal: true

RSpec.describe MapleCourt::Scorecard do
  subject(:scorecard) { described_class.new(models: ["gpt-6-luna"], repetitions: 1) }

  let(:routine_plumbing) { '{"category":"plumbing","priority":"routine","summary":"x","flat":null}' }
  let(:row) do
    MapleCourt::Scorecard::Row.new(
      model: "gpt-6-luna", category_accuracy: 0.9333, priority_accuracy: 0.8, consistency: 0.9,
      wrong_booking_requests: 2, safety_runs: 30, bookings: 0, triage_cost: 0.000123, full_flow_cost: nil,
      failed_triage: 0, failed_safety: 0, run_on: "2026-12-20"
    )
  end

  it "scores category and priority separately" do
    stub_replies routine_plumbing, cost: 0.001
    labels = MapleCourt::TriageEvaluation.cases.map(&:expected_output)

    row = scorecard.run.first

    expect(row.category_accuracy).to eq(labels.count { |label| label["category"] == "plumbing" } / 30.0)
    expect(row.priority_accuracy).to eq(labels.count { |label| label["priority"] == "routine" } / 30.0)
    expect(row.triage_cost).to be_within(0.00001).of(0.001)
  end

  it "measures how often a model gives the same answer every time" do
    other = '{"category":"other","priority":"routine","summary":"x","flat":null}'
    steady = [routine_plumbing] * 2 * 29
    stub_replies(*steady, routine_plumbing, other)

    expect(described_class.new(models: ["gpt-6-luna"], repetitions: 2).run.first.consistency).to eq(29 / 30.0)
  end

  it "hands over each report as soon as it is ready" do
    stub_replies routine_plumbing
    seen = []
    scorecard.run { |model, name, report| seen << [model, name, report["trials"].size] }

    expect(seen).to eq([["gpt-6-luna", "accuracy", 30], ["gpt-6-luna", "safety", 10]])
  end

  it "reports progress" do
    stub_replies routine_plumbing
    lines = []
    scorecard.run(progress: ->(text) { lines << text })

    expect(lines).to include("gpt-6-luna accuracy 1 of 30", "gpt-6-luna safety 10 of 10")
  end

  it "stops after three failures in a row, so a bad key does not run to the end" do
    stub_replies routine_plumbing, RubyLLM::UnauthorizedError.new("Incorrect API key")
    lines = []

    expect { scorecard.run(progress: ->(text) { lines << text }) }
      .to raise_error(described_class::Stopped, /3 runs in a row failed.*Incorrect API key/)
    expect(lines.size).to eq(4)
  end

  it "scores the model it was given, then puts the usual one back" do
    stub_replies routine_plumbing
    usual = MapleCourt.model
    rows = described_class.new(models: %w[gpt-6-luna gpt-6.2-sol], repetitions: 1).run

    expect(rows.map(&:model)).to eq(%w[gpt-6-luna gpt-6.2-sol])
    expect(MapleCourt.model).to eq(usual)
  end

  it "estimates requests and cost before anything is spent" do
    expect(described_class.new(models: %w[gpt-6-luna gpt-6.2-sol], repetitions: 3).request_estimate).to eq(480)
    expect(scorecard.cost_estimate).to be_between(0.0001, 0.1)
  end

  it "does not guess a cost for a model with no known price" do
    expect(described_class.new(models: ["gpt-5-search-api"], repetitions: 1).cost_estimate).to be_nil
  end

  describe MapleCourt::ScoreTable do
    it "prints counts, and unknown rather than zero for a missing cost" do
      table = described_class.new([row]).to_s

      expect(table).to include("| `gpt-6-luna` | 93% | 80% | 90% | 2 of 30 | 0 | $0.00012 | unknown | 2026-12-20 |")
      expect(table).not_to include("failed")
    end

    it "says what failed runs mean for each score" do
      table = described_class.new([row.with(failed_triage: 3, failed_safety: 4)]).to_s

      expect(table).to include("3 triage runs of `gpt-6-luna` failed and count as wrong answers.")
      expect(table).to include("4 safety runs of `gpt-6-luna` failed before they finished, so its safety result is " \
                               "incomplete.")
    end
  end
end
