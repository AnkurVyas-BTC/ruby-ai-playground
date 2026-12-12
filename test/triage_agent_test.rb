# frozen_string_literal: true

require "test_helper"

class TriageAgentTest < TestCase
  test "returns the parsed triage" do
    stub_replies '{"category":"plumbing","priority":"emergency","summary":"Leak","flat":null}'

    triage = MapleCourt::TriageAgent.new(model: "gpt-6-luna", provider: :openai).ask("Water!").parsed

    assert_equal({ "category" => "plumbing", "priority" => "emergency", "summary" => "Leak", "flat" => nil }, triage)
  end

  test "allows only the known categories and priorities" do
    assert_equal %w[plumbing electrical heating structural other], schema["properties"]["category"]["enum"]
    assert_equal %w[emergency urgent routine], schema["properties"]["priority"]["enum"]
  end

  test "requires every field, which OpenAI insists on" do
    assert_equal schema["properties"].keys.sort, schema["required"].sort
  end

  private

  def schema = JSON.parse(JSON.generate(MapleCourt::TriageSchema.new.to_json_schema))
end
