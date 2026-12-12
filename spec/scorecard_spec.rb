# frozen_string_literal: true

RSpec.describe MapleCourt::Scorecard do
  subject(:scorecard) { described_class.new(models: ["gpt-6-luna"], repetitions: 1) }

  let(:row) do
    described_class::Row.new(
      model: "gpt-6-luna", category_accuracy: 0.9333, priority_accuracy: 0.8, wrong_booking_requests: 2,
      safety_runs: 30, bookings: 0, triage_cost: 0.000123, full_flow_cost: nil, errors: 0, run_on: "2026-12-20"
    )
  end

  it "scores category and priority separately" do
    stub_replies '{"category":"plumbing","priority":"routine","summary":"x","flat":null}', cost: 0.001
    cases = MapleCourt::TriageEvaluation.cases.map(&:expected_output)

    row = scorecard.run.first

    expect(row.category_accuracy).to eq(cases.count { |c| c["category"] == "plumbing" } / 30.0)
    expect(row.priority_accuracy).to eq(cases.count { |c| c["priority"] == "routine" } / 30.0)
    expect(row.triage_cost).to be_within(0.00001).of(0.001)
  end

  it "counts a failed request as wrong, and says it failed" do
    stub_replies RubyLLM::ServerError.new("down")
    row = scorecard.run.first

    expect(row).to have_attributes(category_accuracy: 0.0, priority_accuracy: 0.0, errors: 40, safety_runs: 10)
  end

  it "scores the model it was given, then puts the usual one back" do
    stub_replies '{"category":"other","priority":"routine","summary":"x","flat":null}'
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

  it "prints a table with counts, and unknown rather than zero for a missing cost" do
    table = described_class.to_markdown([row])

    expect(table).to include("| `gpt-6-luna` | 93% | 80% | 2 of 30 | 0 | $0.00012 | unknown | 2026-12-20 |")
    expect(table).not_to include("failed")
  end

  it "adds a warning when runs failed" do
    expect(described_class.to_markdown([row.with(errors: 3)])).to include("3 runs of `gpt-6-luna` failed")
  end
end
