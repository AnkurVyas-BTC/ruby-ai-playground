# frozen_string_literal: true

module MapleCourt
  # Technique: human approval, with a hard limit in code.
  #
  # Two separate guards protect the money:
  # 1. requires_approval pauses the agent until a person says yes.
  # 2. Building#book sets the price and refuses anything over the limit, even
  #    if a person approved it.
  #
  # The model chooses a contractor. It never chooses a price.
  class BookContractor < RubyLLM::Tool
    description "Books a contractor to visit a flat. A person has to approve it first."
    parameter :flat, description: "Flat number, such as 4B"
    parameter :contractor_id, description: "Contractor ID from find_contractor, such as C-PLUMB"
    requires_approval

    def initialize(building)
      super()
      @building = building
    end

    def name = "book_contractor"

    def execute(flat:, contractor_id:)
      booking = @building.book(flat:, contractor_id:)
      contractor = @building.contractor(booking.contractor_id)

      { booked: contractor[:name], flat: booking.flat, price: booking.price, available: contractor[:available] }
    rescue Building::BookingError => e
      { error: e.message }
    end
  end
end
