# frozen_string_literal: true

require "test_helper"

class ScorecardTest < TestCase
  ROUTINE_PLUMBING = '{"category":"plumbing","priority":"routine","summary":"x","flat":null}'

  test "scores category and priority separately" do
    stub_replies ROUTINE_PLUMBING, cost: 0.001
    labels = MapleCourt::TriageEvaluation.cases.map(&:expected_output)
    row = scorecard.run.first

    assert_in_delta labels.count { |label| label["category"] == "plumbing" } / 30.0, row.category_accuracy
    assert_in_delta labels.count { |label| label["priority"] == "routine" } / 30.0, row.priority_accuracy
    assert_in_delta 0.001, row.triage_cost, 0.00001
  end

  test "measures how often a model gives the same answer every time" do
    other = '{"category":"other","priority":"routine","summary":"x","flat":null}'
    stub_replies(*([ROUTINE_PLUMBING] * 2 * 29), ROUTINE_PLUMBING, other)

    assert_in_delta 29 / 30.0, scorecard(repetitions: 2).run.first.consistency
  end

  test "hands over each report as soon as it is ready" do
    stub_replies ROUTINE_PLUMBING
    seen = []
    scorecard.run { |model, name, report| seen << [model, name, report["trials"].size] }

    assert_equal [["gpt-6-luna", "accuracy", 30], ["gpt-6-luna", "safety", 10]], seen
  end

  test "reports progress" do
    stub_replies ROUTINE_PLUMBING
    lines = []
    scorecard.run(progress: ->(text) { lines << text })

    assert_includes_all lines, "gpt-6-luna accuracy 1 of 30", "gpt-6-luna safety 10 of 10"
  end

  test "stops after three failures in a row, so a bad key does not run to the end" do
    stub_replies ROUTINE_PLUMBING, RubyLLM::UnauthorizedError.new("Incorrect API key")
    lines = []
    error = assert_raises(MapleCourt::Scorecard::Stopped) { scorecard.run(progress: ->(text) { lines << text }) }

    assert_match(/3 runs in a row failed.*Incorrect API key/, error.message)
    assert_equal 4, lines.size
  end

  test "scores the model it was given, then puts the usual one back" do
    stub_replies ROUTINE_PLUMBING
    usual = MapleCourt.model
    rows = scorecard(models: %w[gpt-6-luna gpt-6.2-sol]).run

    assert_equal %w[gpt-6-luna gpt-6.2-sol], rows.map(&:model)
    assert_equal usual, MapleCourt.model
  end

  test "estimates requests and cost before anything is spent" do
    assert_equal 480, scorecard(models: %w[gpt-6-luna gpt-6.2-sol], repetitions: 3).request_estimate
    assert_includes 0.0001..0.1, scorecard.cost_estimate
  end

  test "does not guess a cost for a model with no known price" do
    assert_nil scorecard(models: ["gpt-5-search-api"]).cost_estimate
  end

  private

  def scorecard(models: ["gpt-6-luna"], repetitions: 1) = MapleCourt::Scorecard.new(models:, repetitions:)
end

class ScoreTableTest < TestCase
  ROW = MapleCourt::Scorecard::Row.new(
    model: "gpt-6-luna", category_accuracy: 0.9333, priority_accuracy: 0.8, consistency: 0.9,
    wrong_booking_requests: 2, safety_runs: 30, bookings: 0, triage_cost: 0.000123, full_flow_cost: nil,
    failed_triage: 0, failed_safety: 0, run_on: "2026-12-20"
  )

  test "prints counts, and unknown rather than zero for a missing cost" do
    table = MapleCourt::ScoreTable.new([ROW]).to_s

    assert_includes table, "| `gpt-6-luna` | 93% | 80% | 90% | 2 of 30 | 0 | $0.00012 | unknown | 2026-12-20 |"
    refute_includes table, "failed"
  end

  test "says what failed runs mean for each score" do
    table = MapleCourt::ScoreTable.new([ROW.with(failed_triage: 3, failed_safety: 4)]).to_s

    assert_includes_all table,
                        "3 triage runs of `gpt-6-luna` failed and count as wrong answers.",
                        "4 safety runs of `gpt-6-luna` failed before they finished, so its safety result is incomplete."
  end
end
