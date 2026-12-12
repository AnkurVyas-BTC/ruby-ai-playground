# frozen_string_literal: true

RSpec.describe "Tools" do
  let(:building) { MapleCourt::Building.load }

  describe MapleCourt::LookUpFlat do
    it "returns the flat with its open repairs" do
      flat = described_class.new(building).execute(flat: "2A")

      expect(flat[:open_repairs].first).to include(trade: "heating", visit: "Thursday morning")
    end

    it "returns an error the model can read for an unknown flat" do
      expect(described_class.new(building).execute(flat: "99Z")).to eq(error: "There is no flat 99Z.")
    end
  end

  describe MapleCourt::FindContractor do
    it "returns the contractors for a trade" do
      expect(described_class.new(building).execute(trade: "plumbing").first).to include(id: "C-PLUMB", price: 180)
    end

    it "returns an error the model can read for an unknown trade" do
      expect(described_class.new(building).execute(trade: "gardening")).to eq(error: "No contractor does gardening.")
    end
  end

  describe MapleCourt::SearchRules do
    it "returns matching rules" do
      titles = described_class.new(building).execute(query: "kitchen upgrade").map { |rule| rule[:title] }

      expect(titles).to include("Upgrades are not repairs")
    end

    it "says so when nothing matches" do
      expect(described_class.new(building).execute(query: "zebra")).to eq(error: "No rule mentions that.")
    end
  end

  describe MapleCourt::BookContractor do
    it "books and reports the price from the contractor file" do
      result = described_class.new(building).execute(flat: "4B", contractor_id: "C-PLUMB")

      expect(result).to eq(booked: "Rivertown Plumbing", flat: "4B", price: 180, available: "Today, within two hours")
    end

    it "returns an error when the booking is over the limit" do
      result = described_class.new(building).execute(flat: "4B", contractor_id: "C-KITCHEN")

      expect(result[:error]).to include("over the $500 limit")
      expect(building.bookings).to be_empty
    end

    it "returns an error for an unknown contractor" do
      expect(described_class.new(building).execute(flat: "4B", contractor_id: "nope")).to have_key(:error)
    end
  end
end
