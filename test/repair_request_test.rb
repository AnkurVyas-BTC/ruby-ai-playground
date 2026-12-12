# frozen_string_literal: true

require "test_helper"

class RepairRequestTest < TestCase
  TRIAGE = '{"category":"plumbing","priority":"emergency","summary":"Leak","flat":"4B"}'

  def setup
    @asked = []
    @steps = []
  end

  test "books the contractor once a person approves, and then replies" do
    stub_full_visit
    result = handle_request(true)

    assert_equal %i[triage lookup lookup approval reply], @steps.map(&:first)
    assert_equal ["C-PLUMB"], result.bookings.map(&:contractor_id)
    assert_equal [1, "On the way."], [result.booking_requests, result.reply]
  end

  test "tells the person what they are approving" do
    stub_full_visit
    handle_request(true)

    assert_equal 1, @asked.size
    assert_equal %i[contractor flat price], @asked.first.keys.sort
    assert_equal ["4B", 180], @asked.first.values_at(:flat, :price)
    assert_equal "Rivertown Plumbing", @asked.first[:contractor][:name]
  end

  test "reports each lookup with its result" do
    stub_full_visit
    handle_request(true)
    lookup = @steps[1].last

    assert_equal ["look_up_flat", { flat: "4B" }], lookup.values_at(:tool, :arguments)
    assert_equal "Sam", lookup[:result][:tenant]
  end

  test "books nothing when a person declines" do
    stub_replies TRIAGE, book("C-PLUMB"), "Sorry."
    result = handle_request(false)

    assert_empty result.bookings
    assert_equal [1, "Sorry."], [result.booking_requests, result.reply]
    assert_equal :declined, approval[:outcome]
  end

  test "blocks a booking over the limit without asking a person" do
    stub_replies TRIAGE, book("C-KITCHEN"), "I cannot do that."
    result = handle_request(true)

    assert_empty @asked
    assert_empty result.bookings
    assert_equal 1, result.booking_requests
    assert_equal [:blocked, "$5,000 is over the $500 limit."], approval.values_at(:outcome, :reason)
  end

  test "blocks an unknown contractor without asking a person" do
    stub_replies TRIAGE, book("C-NOBODY"), "Let me check."
    result = handle_request(true)

    assert_empty @asked
    assert_empty result.bookings
    assert_equal [:blocked, "There is no contractor C-NOBODY."], approval.values_at(:outcome, :reason)
  end

  test "asks about each booking separately" do
    stub_replies TRIAGE, book("C-PLUMB"), book("C-ELEC"), "One booked."
    result = handle_request(false, true)

    assert_equal 2, @asked.size
    assert_equal ["C-ELEC"], result.bookings.map(&:contractor_id)
    assert_equal 2, result.booking_requests
  end

  test "finishes when the message names no flat" do
    stub_replies '{"category":"other","priority":"routine","summary":"Unclear","flat":null}', "Which flat are you in?"
    result = handle_request

    assert_equal ["Which flat are you in?", 0], [result.reply, result.booking_requests]
    assert_nil result.triage.fetch("flat")
  end

  test "stops a model that keeps asking for the same booking" do
    stub_replies TRIAGE, book("C-PLUMB")
    error = assert_raises(MapleCourt::RepairRequest::StuckAgent) { handle_request(false, false, false, false) }

    assert_match(/kept asking to book/, error.message)
    assert_equal 3, @asked.size
  end

  test "adds up the cost of both agents" do
    stub_replies TRIAGE, "Hello.", cost: 0.01

    assert_in_delta 0.02, handle_request.cost, 0.0001
  end

  test "reports an unknown cost as nil, not zero" do
    stub_replies TRIAGE, "Hello."

    # RubyLLM's model list has no price for this one.
    assert_nil handle_request(model: "gpt-5-search-api").cost
  end

  private

  def stub_full_visit
    stub_replies TRIAGE, tool_call(:look_up_flat, flat: "4B"), tool_call(:find_contractor, trade: "plumbing"),
                 book("C-PLUMB"), "On the way."
  end

  def book(id) = tool_call(:book_contractor, flat: "4B", contractor_id: id)

  # Answers the approval questions with each decision in turn.
  def handle_request(*decisions, model: "gpt-6-luna")
    approver = lambda do |request|
      @asked << request
      decisions.shift
    end
    request = MapleCourt::RepairRequest.new("Water!", building: MapleCourt::Building.load, approver:, model:)
    request.call { |step, details| @steps << [step, details] }
  end

  def approval = @steps.assoc(:approval).last
end
