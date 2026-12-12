# frozen_string_literal: true

require "test_helper"

class RecorderTest < TestCase
  CannotRecord = MapleCourt::Recorder::CannotRecord
  TRIAGE = '{"category":"plumbing","priority":"emergency","summary":"Leak","flat":"4B"}'

  def setup
    @look_up = tool_call(:look_up_flat, flat: "4B")
    @plumber = tool_call(:book_contractor, flat: "4B", contractor_id: "C-PLUMB")
    @electrician = tool_call(:book_contractor, flat: "4B", contractor_id: "C-ELEC")
  end

  test "records one run where a person approves and one where they decline" do
    stub_replies TRIAGE, @look_up, @plumber, "Booked.", TRIAGE, @look_up, @plumber, "Sorry."
    data = record("leak")

    assert_equal({ source: "recorded", model: "gpt-6-luna", recorded_on: Date.today.iso8601 },
                 data.slice(:source, :model, :recorded_on))
    assert_equal [{ json: JSON.parse(TRIAGE) },
                  { tool: "look_up_flat", arguments: { flat: "4B" } },
                  { tool: "book_contractor", arguments: { flat: "4B", contractor_id: "C-PLUMB" } }], data[:start]
    assert_equal [{ text: "Booked." }], data[:approved]
    assert_equal [{ text: "Sorry." }], data[:declined]
  end

  test "saves replies that play back" do
    stub_replies TRIAGE, @look_up, @plumber, "Booked.", TRIAGE, @look_up, @plumber, "Sorry."
    replies = MapleCourt::SavedReplies.new(JSON.parse(JSON.generate(record("leak")), symbolize_names: true))
    replies.start
    approver = ->(_) { true.tap { |yes| replies.decided(yes) } }
    result = MapleCourt::RepairRequest.new("x", building: MapleCourt::Building.load, approver:).call

    assert_equal "Booked.", result.reply
    assert_equal ["C-PLUMB"], result.bookings.map(&:contractor_id)
  end

  test "needs only one run when nobody has to decide" do
    stub_replies TRIAGE, @look_up, "Thursday morning.", RubyLLM::ServerError.new("a second run was made")
    data = record("heating")

    assert_equal({ text: "Thursday morning." }, data[:start].last)
    assert_empty data.keys & %i[approved declined]
  end

  test "tries again when the two runs differ before the decision" do
    stub_replies TRIAGE, @plumber, "Booked.", TRIAGE, @electrician, "Sorry.",
                 TRIAGE, @plumber, "Booked.", TRIAGE, @plumber, "Sorry."

    assert_equal [{ text: "Sorry." }], record("leak")[:declined]
  end

  test "gives up after three tries" do
    stub_replies(*([TRIAGE, @plumber, "Booked.", TRIAGE, @electrician, "Sorry."] * 3))

    assert_match(/3 tries/, assert_raises(CannotRecord) { record("leak") }.message)
  end

  test "rejects a run that asks to book twice, because the demo has one decision" do
    stub_replies(*([TRIAGE, @plumber, @electrician, "Done."] * 6))

    assert_raises(CannotRecord) { record("leak") }
  end

  test "rejects a run whose booking was blocked, because nobody was asked" do
    stub_replies(*([TRIAGE, tool_call(:book_contractor, flat: "4B", contractor_id: "C-KITCHEN"), "No."] * 6))

    assert_raises(CannotRecord) { record("leak") }
  end

  test "refuses to replace the scripted worst case" do
    assert_match(/always scripted/, assert_raises(CannotRecord) { record("injection") }.message)
  end

  private

  def record(name) = MapleCourt::Recorder.new(name, model: "gpt-6-luna").record
end
