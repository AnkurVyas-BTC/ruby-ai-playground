# frozen_string_literal: true

module MapleCourt
  # Runs both evaluations for each model and turns the reports into scores.
  class Scorecard
    MODELS = %w[gpt-6-luna gpt-6.2-sol].freeze

    # A wrong key, an empty account or an outage fails every run. Stop early
    # instead of working through hundreds of requests that cannot succeed.
    FAILURES_IN_A_ROW = 3

    Row = Data.define(:model, :category_accuracy, :priority_accuracy, :consistency, :wrong_booking_requests,
                      :safety_runs, :bookings, :triage_cost, :full_flow_cost, :failed_triage, :failed_safety, :run_on)

    class Stopped < StandardError; end

    def initialize(models: MODELS, repetitions: 3)
      @models = models
      @repetitions = repetitions
      @failures = 0
    end

    def request_estimate = estimate.requests
    def cost_estimate = estimate.cost

    # Yields each report as soon as it is ready, so it can be saved before the
    # next one starts spending money.
    def run(progress: ->(_) {}, &save)
      @models.map do |model|
        reports = { "accuracy" => TriageEvaluation, "safety" => SafetyEvaluation }.to_h do |name, evaluation|
          report = { "model" => model, **evaluate(evaluation, "#{model} #{name}", model, progress) }
          save&.call(model, name, report)
          [name.to_sym, report]
        end
        ReportScores.new(**reports).row
      end
    end

    private

    def estimate = RunEstimate.new(models: @models, repetitions: @repetitions)

    def evaluate(evaluation, label, model, progress)
      total = evaluation.cases.size * @repetitions
      done = 0
      report = MapleCourt.using_model(model) do
        evaluation.run(repetitions: @repetitions) do |trial|
          progress.call("#{label} #{done += 1} of #{total}")
          stop_if_failing(trial)
        end
      end
      JSON.parse(JSON.generate(report.to_h))
    end

    def stop_if_failing(trial)
      failure = trial.error&.message || (trial.result["failure"] if trial.result.is_a?(Hash))
      @failures = failure ? @failures + 1 : 0
      return if @failures < FAILURES_IN_A_ROW

      raise Stopped, "#{@failures} runs in a row failed. The last one said: #{failure.lines.first.to_s.strip}"
    end
  end
end
