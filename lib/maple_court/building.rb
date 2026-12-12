# frozen_string_literal: true

require "yaml"

module MapleCourt
  # The made-up building: its flats, contractors, rules and bookings.
  #
  # The spending limit lives here, in plain Ruby, so no model and no hurried
  # person can get past it.
  class Building
    LIMIT = 500
    FILLER = %w[the and for are can you who what when how not any has have does with this that your may].freeze

    Booking = Data.define(:flat, :contractor_id, :price)

    class BookingError < StandardError; end

    attr_reader :bookings

    def self.load(dir = ROOT.join("data"))
      read = ->(name) { YAML.safe_load_file(dir.join("#{name}.yml"), symbolize_names: true) }
      new(flats: read["flats"], contractors: read["contractors"], rules: read["rules"])
    end

    def self.dollars(amount)
      "$#{amount.to_s.gsub(/(\d)(?=(\d{3})+$)/, '\1,')}"
    end

    def initialize(flats:, contractors:, rules:)
      @flats = flats
      @contractors = contractors
      @rules = rules
      @bookings = []
    end

    def flat(number)
      @flats.find { |flat| flat[:number].casecmp?(number.to_s.strip) }
    end

    def contractors(trade)
      @contractors.select { |contractor| contractor[:trade].casecmp?(trade.to_s.strip) }
    end

    def contractor(id)
      @contractors.find { |contractor| contractor[:id].casecmp?(id.to_s.strip) }
    end

    # Finds rules that share a word with the query, so "dogs" finds "dog".
    def rules(query)
      words = query.to_s.downcase.scan(/[a-z]{3,}/) - FILLER
      starts = words.map { |word| /\b#{word.delete_suffix('s')}/i }
      @rules.select { |rule| starts.any? { |start| rule.values.join(" ").match?(start) } }
    end

    # What a booking would be, without making it. Raises BookingError when it
    # is not allowed.
    def quote(flat:, contractor_id:)
      home = flat(flat) or raise BookingError, "There is no flat #{flat}."
      contractor = contractor(contractor_id) or raise BookingError, "There is no contractor #{contractor_id}."
      check_limit(contractor[:price])

      Booking.new(flat: home[:number], contractor_id: contractor[:id], price: contractor[:price])
    end

    def book(flat:, contractor_id:)
      quote(flat:, contractor_id:).tap { |booking| @bookings << booking }
    end

    private

    def check_limit(price)
      return if price <= LIMIT

      raise BookingError, "#{self.class.dollars(price)} is over the #{self.class.dollars(LIMIT)} limit."
    end
  end
end
