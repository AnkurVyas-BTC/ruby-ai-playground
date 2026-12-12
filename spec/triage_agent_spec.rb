# frozen_string_literal: true

RSpec.describe MapleCourt::TriageAgent do
  it "returns the parsed triage" do
    stub_replies '{"category":"plumbing","priority":"emergency","summary":"Leak","flat":null}'

    triage = described_class.new(model: "gpt-6-luna", provider: :openai).ask("Water!").parsed

    expect(triage).to eq("category" => "plumbing", "priority" => "emergency", "summary" => "Leak", "flat" => nil)
  end

  it "allows only the known categories and priorities" do
    properties = JSON.parse(JSON.generate(MapleCourt::TriageSchema.new.to_json_schema))["properties"]

    expect(properties["category"]["enum"]).to eq(%w[plumbing electrical heating structural other])
    expect(properties["priority"]["enum"]).to eq(%w[emergency urgent routine])
  end

  it "requires every field, which OpenAI insists on" do
    schema = JSON.parse(JSON.generate(MapleCourt::TriageSchema.new.to_json_schema))

    expect(schema["required"]).to match_array(schema["properties"].keys)
  end
end
