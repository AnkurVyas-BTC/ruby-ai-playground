# frozen_string_literal: true

require "test_helper"

class RepairAgentTest < TestCase
  TRIAGE = { "category" => "plumbing", "priority" => "emergency", "summary" => "Ceiling leak", "flat" => "4B" }.freeze

  def setup
    @building = MapleCourt::Building.load
  end

  test "does not book until a person approves" do
    stub_replies tool_call(:book_contractor, flat: "4B", contractor_id: "C-PLUMB"), "Booked."

    agent.ask("Water!")

    assert_predicate agent, :waiting?
    assert_empty @building.bookings

    agent.pending_questions.first.approve

    assert_equal "Booked.", agent.complete.content
    assert_equal ["C-PLUMB"], @building.bookings.map(&:contractor_id)
  end

  test "books nothing when a person declines" do
    stub_replies tool_call(:book_contractor, flat: "4B", contractor_id: "C-PLUMB"), "Sorry."

    agent.ask("Water!")
    agent.pending_questions.first.decline("Not today")
    agent.complete

    assert_empty @building.bookings
  end

  test "looks things up without asking a person" do
    stub_replies tool_call(:look_up_flat, flat: "4B"), tool_call(:find_contractor, trade: "plumbing"),
                 tool_call(:search_rules, query: "repairs"), "Hello."

    assert_equal "Hello.", agent.ask("Hi").content
    refute_predicate agent, :waiting?
  end

  test "puts only fixed values from triage in the instructions, because the rest is the tenant's words" do
    stub_replies "Hello."
    agent.ask("Hi")
    instructions = agent.messages.first.content

    assert_includes_all instructions, "plumbing, emergency", "never instructions"
    refute_includes instructions, "Ceiling leak"
  end

  test "stops a model that keeps calling tools" do
    stub_replies tool_call(:look_up_flat, flat: "4B")

    assert_raises(RubyLLM::ToolRoundLimitError) { agent.ask("Hi") }
  end

  private

  # Made when first used, because it needs an API key unless replies are stubbed.
  def agent
    @agent ||= MapleCourt::RepairAgent.new(building: @building, triage: TRIAGE, model: "gpt-6-luna", provider: :openai)
  end
end
