# frozen_string_literal: true

module MapleCourt
  # Technique: scoring without an AI grader.
  #
  # Every answer is one of a few known words, so plain Ruby can mark it. That
  # makes a score cheap, repeatable and easy to argue with.
  class TriageEvaluation < RubyLLM::Evaluation
    dataset File.join(__dir__, "triage_evaluation.yml")
    evaluator false

    def perform(message)
      response = TriageAgent.new(model: MapleCourt.model, provider: :openai).ask(message)
      TriageSchema.check!(response.parsed).merge("answered_by" => response.model)
    end

    def assertions
      assert_equal expected_output["category"], result["category"]
      assert_equal expected_output["priority"], result["priority"]
    end
  end
end
