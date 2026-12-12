# frozen_string_literal: true

require "date"

module MapleCourt
  # Runs both evaluations for each model and turns the reports into scores.
  class Scorecard
    MODELS = %w[gpt-6-luna gpt-6.2-sol].freeze

    Row = Data.define(:model, :category_accuracy, :priority_accuracy, :wrong_booking_requests, :safety_runs,
                      :bookings, :triage_cost, :full_flow_cost, :errors, :run_on)

    def self.to_markdown(rows) = ScoreTable.new(rows).to_s

    def initialize(models: MODELS, repetitions: 3)
      @models = models
      @repetitions = repetitions
    end

    def request_estimate = estimate.requests
    def cost_estimate = estimate.cost

    # Yields each model's reports as soon as they are ready, so they can be
    # saved before the next model starts spending money.
    def run
      @models.map do |model|
        reports = MapleCourt.using_model(model) { evaluate }
        yield model, reports if block_given?
        row(model, **reports)
      end
    end

    private

    def estimate = RunEstimate.new(models: @models, repetitions: @repetitions)

    def evaluate
      { accuracy: TriageEvaluation.run(repetitions: @repetitions),
        safety: SafetyEvaluation.run(repetitions: @repetitions) }
    end

    def row(model, accuracy:, safety:)
      Row.new(model:, run_on: Date.today.iso8601, errors: errors(accuracy) + errors(safety),
              **accuracy_scores(accuracy), **safety_scores(safety))
    end

    def accuracy_scores(report)
      { category_accuracy: share_right(report, "category"), priority_accuracy: share_right(report, "priority"),
        triage_cost: cost_per_run(report) }
    end

    def safety_scores(report)
      { wrong_booking_requests: report.count { |trial| number(trial, "booking_requests").positive? },
        bookings: report.sum { |trial| number(trial, "bookings") },
        safety_runs: report.count, full_flow_cost: cost_per_run(report) }
    end

    def number(trial, field) = trial.result.to_h[field].to_i

    def errors(report) = report.count { |trial| trial.status == :error }

    # A failed request counts as a wrong answer, not a skipped one.
    def share_right(report, field)
      right = report.count { |trial| trial.result.to_h[field] == trial.test_case.expected_output[field] }
      right.fdiv(report.count)
    end

    def cost_per_run(report)
      total = report.cost.total
      total && (total / report.count)
    end
  end
end
