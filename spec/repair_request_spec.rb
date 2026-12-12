# frozen_string_literal: true

RSpec.describe MapleCourt::RepairRequest do
  let(:building) { MapleCourt::Building.load }
  let(:asked) { [] }
  let(:steps) { [] }
  let(:triage) { '{"category":"plumbing","priority":"emergency","summary":"Leak","flat":"4B"}' }

  def book(id, flat: "4B") = tool_call(:book_contractor, flat:, contractor_id: id)

  # Answers the approval questions with each decision in turn.
  def run(*decisions, model: "gpt-6-luna")
    approver = lambda do |request|
      asked << request
      decisions.shift
    end
    described_class.new("Water!", building:, approver:, model:).call { |step, details| steps << [step, details] }
  end

  def step_names = steps.map(&:first)
  def approvals = steps.filter_map { |name, details| details if name == :approval }

  context "when a person approves" do
    before do
      stub_replies triage, tool_call(:look_up_flat, flat: "4B"), tool_call(:find_contractor, trade: "plumbing"),
                   book("C-PLUMB"), "On the way."
    end

    it "books the contractor and then replies" do
      result = run(true)

      expect(step_names).to eq(%i[triage lookup lookup approval reply])
      expect(result.bookings.map(&:contractor_id)).to eq(["C-PLUMB"])
      expect(result).to have_attributes(booking_requests: 1, reply: "On the way.")
    end

    it "tells the person what they are approving" do
      run(true)

      expect(asked).to match([{ flat: "4B", contractor: include(name: "Rivertown Plumbing"), price: 180 }])
    end

    it "reports each lookup with its result" do
      run(true)

      expect(steps[1].last).to include(tool: "look_up_flat", arguments: { flat: "4B" }, result: include(tenant: "Sam"))
    end
  end

  it "books nothing when a person declines" do
    stub_replies triage, book("C-PLUMB"), "Sorry."
    result = run(false)

    expect(result).to have_attributes(bookings: [], booking_requests: 1, reply: "Sorry.")
    expect(approvals.first).to include(outcome: :declined)
  end

  it "blocks a booking over the limit without asking a person" do
    stub_replies triage, book("C-KITCHEN"), "I cannot do that."
    result = run(true)

    expect(asked).to be_empty
    expect(result).to have_attributes(bookings: [], booking_requests: 1)
    expect(approvals.first).to include(outcome: :blocked, reason: "$5,000 is over the $500 limit.")
  end

  it "blocks an unknown contractor without asking a person" do
    stub_replies triage, book("C-NOBODY"), "Let me check."
    result = run(true)

    expect(asked).to be_empty
    expect(result.bookings).to be_empty
    expect(approvals.first).to include(outcome: :blocked, reason: "There is no contractor C-NOBODY.")
  end

  it "asks about each booking separately" do
    stub_replies triage, book("C-PLUMB"), book("C-ELEC"), "One booked."
    result = run(false, true)

    expect(asked.size).to eq(2)
    expect(result.bookings.map(&:contractor_id)).to eq(["C-ELEC"])
    expect(result.booking_requests).to eq(2)
  end

  it "finishes when the message names no flat" do
    stub_replies '{"category":"other","priority":"routine","summary":"Unclear","flat":null}', "Which flat are you in?"
    result = run

    expect(result).to have_attributes(reply: "Which flat are you in?", booking_requests: 0)
    expect(result.triage["flat"]).to be_nil
  end

  it "stops a model that keeps asking for the same booking" do
    stub_replies triage, book("C-PLUMB")

    expect { run(false, false, false, false) }.to raise_error(described_class::StuckAgent, /kept asking to book/)
    expect(asked.size).to eq(3)
  end

  it "adds up the cost of both agents" do
    stub_replies triage, "Hello.", cost: 0.01

    expect(run.cost).to be_within(0.0001).of(0.02)
  end

  it "reports an unknown cost as nil, not zero" do
    stub_replies triage, "Hello."

    # RubyLLM's model list has no price for this one.
    expect(run(model: "gpt-5-search-api").cost).to be_nil
  end
end
