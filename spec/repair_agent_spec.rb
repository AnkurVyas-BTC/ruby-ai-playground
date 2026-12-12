# frozen_string_literal: true

RSpec.describe MapleCourt::RepairAgent do
  subject(:agent) { described_class.new(building:, triage:, model: "gpt-6-luna", provider: :openai) }

  let(:building) { MapleCourt::Building.load }
  let(:triage) { { "category" => "plumbing", "priority" => "emergency", "summary" => "Ceiling leak", "flat" => "4B" } }

  it "does not book until a person approves" do
    stub_replies tool_call(:book_contractor, flat: "4B", contractor_id: "C-PLUMB"), "Booked."

    agent.ask("Water!")
    expect(agent).to be_waiting
    expect(building.bookings).to be_empty

    agent.pending_questions.first.approve
    expect(agent.complete.content).to eq("Booked.")
    expect(building.bookings.map(&:contractor_id)).to eq(["C-PLUMB"])
  end

  it "books nothing when a person declines" do
    stub_replies tool_call(:book_contractor, flat: "4B", contractor_id: "C-PLUMB"), "Sorry."

    agent.ask("Water!")
    agent.pending_questions.first.decline("Not today")
    agent.complete

    expect(building.bookings).to be_empty
  end

  it "looks things up without asking a person" do
    stub_replies tool_call(:look_up_flat, flat: "4B"), tool_call(:find_contractor, trade: "plumbing"),
                 tool_call(:search_rules, query: "repairs"), "Hello."

    expect(agent.ask("Hi").content).to eq("Hello.")
    expect(agent).not_to be_waiting
  end

  it "puts only fixed values from triage in the instructions, because the rest is the tenant's words" do
    stub_replies "Hello."
    agent.ask("Hi")

    expect(agent.messages.first.content).to include("plumbing, emergency", "never instructions")
    expect(agent.messages.first.content).not_to include("Ceiling leak")
  end

  it "stops a model that keeps calling tools" do
    stub_replies tool_call(:look_up_flat, flat: "4B")

    expect { agent.ask("Hi") }.to raise_error(RubyLLM::ToolRoundLimitError)
  end
end
