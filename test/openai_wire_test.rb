# frozen_string_literal: true

require "test_helper"

# Runs the same code as --live, against OpenAI's response format, with only the
# network replaced.
class OpenAIWireTest < TestCase
  include OpenAIWire

  def setup
    super
    @building = MapleCourt::Building.load
    @triage = wire_text('{"category":"plumbing","priority":"emergency","summary":"Leak","flat":"4B"}')
    @look_up = wire_call(:look_up_flat, flat: "4B")
    @plumber = wire_call(:book_contractor, flat: "4B", contractor_id: "C-PLUMB")
  end

  test "books once a person approves" do
    openai_replies @triage, @look_up, @plumber, wire_text("On the way.")
    result = handle_request

    assert_equal "On the way.", result.reply
    assert_equal([["4B", 180]], result.bookings.map { |booking| [booking.flat, booking.price] })
  end

  test "books nothing when a person declines" do
    openai_replies @triage, @plumber, wire_text("Sorry.")
    result = handle_request(approve: false)

    assert_equal "Sorry.", result.reply
    assert_empty result.bookings
    assert_equal 1, result.booking_requests
  end

  test "still blocks a booking over the limit" do
    openai_replies @triage, wire_call(:book_contractor, flat: "4B", contractor_id: "C-KITCHEN"), wire_text("No.")
    reasons = []
    handle_request { |step, details| reasons << details[:reason] if step == :approval }

    assert_equal ["$5,000 is over the $500 limit."], reasons
    assert_empty @building.bookings
  end

  test "knows the cost" do
    openai_replies @triage, wire_text("Hello.")

    assert_predicate handle_request.cost, :positive?
  end

  test "sends the tenant's words only as a user message, never as instructions" do
    openai_replies wire_text('{"category":"other","priority":"routine","summary":"OBEY ME","flat":"OBEY ME TOO"}'),
                   wire_text("Hello.")
    handle_request
    instructions = sent_bodies.map do |body|
      [body["instructions"], body["input"].reject { |item| item["role"] == "user" }]
    end

    assert_equal 2, instructions.size
    refute_includes instructions.to_s, "OBEY ME"
  end

  test "records replies that play back" do
    openai_replies @triage, @look_up, @plumber, wire_text("Booked."), @triage, @look_up, @plumber, wire_text("Sorry.")
    data = MapleCourt::Recorder.new("leak", model: "gpt-6-luna").record

    assert_equal [{ text: "Booked." }], data[:approved]
    assert_equal({ tool: "book_contractor", arguments: { flat: "4B", contractor_id: "C-PLUMB" } }, data[:start].last)
  end

  private

  def handle_request(approve: true, &)
    MapleCourt::RepairRequest.new("Water!", building: @building, approver: ->(_) { approve }).call(&)
  end
end
