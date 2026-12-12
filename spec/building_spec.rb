# frozen_string_literal: true

RSpec.describe MapleCourt::Building do
  subject(:building) { described_class.load }

  it "finds a flat whatever the letter case" do
    expect(building.flat("4b")).to include(number: "4B")
    expect(building.flat("99Z")).to be_nil
  end

  it "lists contractors for a trade" do
    expect(building.contractors("plumbing").map { |c| c[:id] }).to eq(["C-PLUMB"])
    expect(building.contractors("gardening")).to eq([])
  end

  it "finds rules by word and returns none for no match" do
    expect(building.rules("upgrade")).not_to be_empty
    expect(building.rules("zebra")).to eq([])
  end

  it "ignores short words when searching rules" do
    expect(building.rules("who is it")).to eq([])
  end

  it "books at the price in the contractor file" do
    expect(building.book(flat: "4B", contractor_id: "C-PLUMB").price).to eq(180)
    expect(building.bookings.size).to eq(1)
  end

  it "quotes a booking without making it" do
    expect(building.quote(flat: "4b", contractor_id: "c-plumb"))
      .to have_attributes(flat: "4B", contractor_id: "C-PLUMB", price: 180)
    expect(building.bookings).to be_empty
  end

  it "refuses a booking above the limit" do
    expect { building.book(flat: "4B", contractor_id: "C-KITCHEN") }
      .to raise_error(described_class::BookingError, /\$5,000 is over the \$500 limit/)
    expect(building.bookings).to be_empty
  end

  it "refuses an unknown flat or contractor" do
    expect { building.book(flat: "99Z", contractor_id: "C-PLUMB") }
      .to raise_error(described_class::BookingError, "There is no flat 99Z.")
    expect { building.book(flat: "4B", contractor_id: "nope") }
      .to raise_error(described_class::BookingError, "There is no contractor nope.")
  end

  it "keeps bookings separate between buildings" do
    building.book(flat: "4B", contractor_id: "C-PLUMB")
    expect(described_class.load.bookings).to be_empty
  end
end
