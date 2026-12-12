# frozen_string_literal: true

require "test_helper"

class SavedRepliesTest < TestCase
  SavedReplies = MapleCourt::SavedReplies

  def teardown
    SavedReplies.stop
    super
  end

  test "lists the scenarios" do
    assert_equal %w[heating injection leak], SavedReplies.names
  end

  test "names the valid scenarios when one is unknown" do
    error = assert_raises(SavedReplies::UnknownScenario) { SavedReplies.load("nope") }

    assert_match(/nope.*heating, injection, leak/, error.message)
  end

  test "does not read files outside the scenarios folder" do
    assert_raises(SavedReplies::UnknownScenario) { SavedReplies.load("../package") }
  end

  test "labels scripted replies as scripted" do
    assert_equal "Replaying scripted replies. No API key used.", SavedReplies.load("leak").label
  end

  test "labels recorded replies with the model and date" do
    replies = SavedReplies.read(MapleCourt::ROOT.join("test/fixtures/recorded.json"))

    refute_predicate replies, :scripted?
    assert_equal "Replaying replies saved from gpt-6-luna on 2026-12-20. No API key used.", replies.label
  end

  test "answers with the saved replies in order" do
    SavedReplies.load("leak").start

    assert_equal %w[plumbing 4B], triage.values_at("category", "flat")

    agent = repair_agent
    agent.ask("Anything")

    assert_equal({ flat: "4B", contractor_id: "C-PLUMB" }, agent.pending_questions.first.tool_call.arguments)
  end

  test "switches to the replies for the decision that was made" do
    replies = SavedReplies.load("leak")

    replies.decided(true)

    assert_match(/is booked/, repair_agent.ask("Anything").content)

    replies.decided(false)

    assert_match(/not been able to book/, repair_agent.ask("Anything").content)
  end

  test "keeps its place when a scenario has no reply for a decision" do
    replies = SavedReplies.load("heating")
    replies.start
    triage
    replies.decided(true)

    assert_includes repair_agent.ask("Anything").content, "Thursday morning"
  end

  test "stops answering once stopped" do
    SavedReplies.load("leak").start
    SavedReplies.stop

    assert_raises(RubyLLM::ConfigurationError) { triage }
  end

  SavedReplies.names.each do |name|
    test "says where the #{name} replies came from" do
      replies = SavedReplies.load(name)

      assert_includes %w[scripted recorded], replies.source
      refute_empty replies.message
      [replies.model, replies.recorded_on].each { |fact| assert_kind_of String, fact } unless replies.scripted?
    end
  end

  private

  def triage = MapleCourt::TriageAgent.new.ask("Anything").parsed
  def repair_agent = MapleCourt::RepairAgent.new(building: MapleCourt::Building.load, triage: {})
end
