# frozen_string_literal: true

require "date"

module MapleCourt
  # Saves a real model's replies, so the demo can play them back for free.
  #
  # Runs the scenario twice, once approving and once declining. Both runs have
  # to reach the decision the same way, because the demo plays one beginning
  # and then whichever ending the person chose.
  class Recorder
    ALWAYS_SCRIPTED = "injection"
    TRIES = 3

    class CannotRecord < StandardError; end

    def initialize(name, model: MapleCourt.model)
      @name = name
      @model = model
      @message = SavedReplies.load(name).message
    end

    def record
      raise CannotRecord, "#{@name} is always scripted, to show the worst case." if @name == ALWAYS_SCRIPTED

      { source: "recorded", model: @model, recorded_on: Date.today.iso8601, message: @message, **replies }
    end

    private

    def replies
      TRIES.times do
        start, approved = run(approve: true)
        return { start: } unless approved

        other_start, declined = run(approve: false)
        return { start:, approved:, declined: } if declined && same_calls?(start, other_start)
      end
      raise CannotRecord, "The model did not reach the decision the same way twice in #{TRIES} tries."
    end

    # Returns the replies before and after the decision. There is no second
    # part when nobody had to decide.
    def run(approve:)
      result = RepairRequest.new(@message, building: Building.load, approver: ->(_) { approve }, model: @model).call
      replies = [{ json: result.triage }, *agent_replies(result.messages)]
      return [replies, nil] if result.booking_requests.zero?

      decision = replies.index { |reply| reply[:tool] == "book_contractor" }
      [replies[..decision], replies[(decision + 1)..]]
    end

    def agent_replies(messages)
      messages.select { |message| message.role == :assistant }.map do |message|
        call = message.tool_calls&.values&.first
        call ? { tool: call.name, arguments: call.arguments } : { text: message.content }
      end
    end

    def same_calls?(one, other)
      one.drop(1) == other.drop(1)
    end
  end
end
