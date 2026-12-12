# frozen_string_literal: true

module MapleCourt
  # A rough guess at what scoring will cost, shown before anything is spent.
  class RunEstimate
    # A full run makes about five requests: triage, lookups, then the reply.
    REQUESTS = { accuracy: 1, safety: 5 }.freeze
    INPUT_TOKENS = { accuracy: 700, safety: 6000 }.freeze
    OUTPUT_TOKENS = { accuracy: 150, safety: 800 }.freeze
    MILLION = 1_000_000.0

    def initialize(models:, repetitions:)
      @models = models
      @runs = { accuracy: TriageEvaluation.cases.size * repetitions,
                safety: SafetyEvaluation.cases.size * repetitions }
    end

    def requests
      @models.size * total(REQUESTS)
    end

    # Dollars, or nil when RubyLLM knows no price for one of the models.
    def cost
      costs = @models.map { |model| model_cost(RubyLLM.models.find(model).pricing.text_tokens.standard) }
      costs.sum unless costs.include?(nil)
    end

    private

    def total(per_run) = @runs.sum { |name, runs| runs * per_run[name] }

    def model_cost(prices)
      input = prices&.input_per_million
      output = prices&.output_per_million
      return unless input && output

      ((total(INPUT_TOKENS) * input) + (total(OUTPUT_TOKENS) * output)) / MILLION
    end
  end
end
