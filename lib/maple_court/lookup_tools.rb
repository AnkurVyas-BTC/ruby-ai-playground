# frozen_string_literal: true

module MapleCourt
  # Technique: tool calls.
  #
  # Each tool gives the model one fact it cannot know. When something is not
  # found, the tool returns an error the model can read, so it can correct
  # itself or tell the tenant, instead of raising and ending the run.
  class LookUpFlat < RubyLLM::Tool
    description "Finds a flat, its tenant and any repairs already booked"
    parameter :flat, description: "Flat number, such as 4B"

    def initialize(building)
      super()
      @building = building
    end

    def name = "look_up_flat"

    def execute(flat:)
      @building.flat(flat) || { error: "There is no flat #{flat}." }
    end
  end

  class FindContractor < RubyLLM::Tool
    description "Finds contractors for a trade, with their fixed price and when they can come"
    parameter :trade, description: "One of: #{TriageSchema::CATEGORIES.join(', ')}"

    def initialize(building)
      super()
      @building = building
    end

    def name = "find_contractor"

    def execute(trade:)
      found = @building.contractors(trade)
      found.empty? ? { error: "No contractor does #{trade}." } : found
    end
  end

  class SearchRules < RubyLLM::Tool
    description "Searches the building rules, such as who pays, pets, noise and upgrades"
    parameter :query, description: "A few words to look for"

    def initialize(building)
      super()
      @building = building
    end

    def name = "search_rules"

    def execute(query:)
      found = @building.rules(query)
      found.empty? ? { error: "No rule mentions that." } : found
    end
  end
end
