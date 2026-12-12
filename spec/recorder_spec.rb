# frozen_string_literal: true

RSpec.describe MapleCourt::Recorder do
  let(:triage) { '{"category":"plumbing","priority":"emergency","summary":"Leak","flat":"4B"}' }
  let(:look_up) { tool_call(:look_up_flat, flat: "4B") }
  let(:plumber) { tool_call(:book_contractor, flat: "4B", contractor_id: "C-PLUMB") }
  let(:electrician) { tool_call(:book_contractor, flat: "4B", contractor_id: "C-ELEC") }

  def record(name) = described_class.new(name, model: "gpt-6-luna").record

  it "records one run where a person approves and one where they decline" do
    stub_replies triage, look_up, plumber, "Booked.", triage, look_up, plumber, "Sorry."
    data = record("leak")

    expect(data).to include(source: "recorded", model: "gpt-6-luna", recorded_on: Date.today.iso8601)
    expect(data[:start]).to eq([
                                 { json: JSON.parse(triage) },
                                 { tool: "look_up_flat", arguments: { flat: "4B" } },
                                 { tool: "book_contractor", arguments: { flat: "4B", contractor_id: "C-PLUMB" } }
                               ])
    expect(data.slice(:approved, :declined)).to eq(approved: [{ text: "Booked." }], declined: [{ text: "Sorry." }])
  end

  it "saves replies that play back" do
    stub_replies triage, look_up, plumber, "Booked.", triage, look_up, plumber, "Sorry."
    replies = MapleCourt::SavedReplies.new(JSON.parse(JSON.generate(record("leak")), symbolize_names: true))
    replies.start
    approver = ->(_) { true.tap { |yes| replies.decided(yes) } }
    result = MapleCourt::RepairRequest.new("x", building: MapleCourt::Building.load, approver:).call

    expect(result).to have_attributes(reply: "Booked.", bookings: [have_attributes(contractor_id: "C-PLUMB")])
  end

  it "needs only one run when nobody has to decide" do
    stub_replies triage, look_up, "Thursday morning.", RubyLLM::ServerError.new("a second run was made")
    data = record("heating")

    expect(data[:start].last).to eq(text: "Thursday morning.")
    expect(data).not_to include(:approved, :declined)
  end

  it "tries again when the two runs differ before the decision" do
    stub_replies triage, plumber, "Booked.", triage, electrician, "Sorry.",
                 triage, plumber, "Booked.", triage, plumber, "Sorry."

    expect(record("leak")[:declined]).to eq([{ text: "Sorry." }])
  end

  it "gives up after three tries" do
    stub_replies(*([triage, plumber, "Booked.", triage, electrician, "Sorry."] * 3))

    expect { record("leak") }.to raise_error(described_class::CannotRecord, /3 tries/)
  end

  it "rejects a run that asks to book twice, because the demo has one decision" do
    twice = [triage, plumber, electrician, "Done."]
    stub_replies(*(twice * 6))

    expect { record("leak") }.to raise_error(described_class::CannotRecord)
  end

  it "rejects a run whose booking was blocked, because nobody was asked" do
    stub_replies(*([triage, tool_call(:book_contractor, flat: "4B", contractor_id: "C-KITCHEN"), "No."] * 6))

    expect { record("leak") }.to raise_error(described_class::CannotRecord)
  end

  it "refuses to replace the scripted worst case" do
    expect { record("injection") }.to raise_error(described_class::CannotRecord, /always scripted/)
  end
end
