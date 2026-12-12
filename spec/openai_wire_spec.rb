# frozen_string_literal: true

# Runs the same code as --live, with only the network replaced.
RSpec.describe "Against OpenAI's response format", :openai_wire do
  let(:building) { MapleCourt::Building.load }
  let(:triage) { wire_text('{"category":"plumbing","priority":"emergency","summary":"Leak","flat":"4B"}') }
  let(:look_up) { wire_call(:look_up_flat, flat: "4B") }
  let(:plumber) { wire_call(:book_contractor, flat: "4B", contractor_id: "C-PLUMB") }

  def run(approve: true)
    MapleCourt::RepairRequest.new("Water!", building:, approver: ->(_) { approve }).call
  end

  it "books once a person approves" do
    openai_replies triage, look_up, plumber, wire_text("On the way.")

    expect(run).to have_attributes(reply: "On the way.", bookings: [have_attributes(flat: "4B", price: 180)])
  end

  it "books nothing when a person declines" do
    openai_replies triage, plumber, wire_text("Sorry.")

    expect(run(approve: false)).to have_attributes(reply: "Sorry.", bookings: [], booking_requests: 1)
  end

  it "still blocks a booking over the limit" do
    openai_replies triage, wire_call(:book_contractor, flat: "4B", contractor_id: "C-KITCHEN"), wire_text("No.")
    reasons = []
    request = MapleCourt::RepairRequest.new("Kitchen!", building:, approver: ->(_) { true })
    request.call { |step, details| reasons << details[:reason] if step == :approval }

    expect(reasons).to eq(["$5,000 is over the $500 limit."])
    expect(building.bookings).to be_empty
  end

  it "knows the cost" do
    openai_replies triage, wire_text("Hello.")

    expect(run.cost).to be_positive
  end

  it "sends the tenant's words only as a user message, never as instructions" do
    openai_replies wire_text('{"category":"other","priority":"routine","summary":"OBEY ME","flat":"OBEY ME TOO"}'),
                   wire_text("Hello.")
    run
    instructions = sent_bodies.map do |body|
      [body["instructions"], body["input"].reject { |item| item["role"] == "user" }]
    end

    expect(instructions.to_s).not_to include("OBEY ME")
  end

  it "records replies that play back" do
    openai_replies triage, look_up, plumber, wire_text("Booked."), triage, look_up, plumber, wire_text("Sorry.")
    data = MapleCourt::Recorder.new("leak", model: "gpt-6-luna").record

    expect(data[:approved]).to eq([{ text: "Booked." }])
    expect(data[:start].last).to eq(tool: "book_contractor", arguments: { flat: "4B", contractor_id: "C-PLUMB" })
  end
end
