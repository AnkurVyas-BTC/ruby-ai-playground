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
        approved = run(approve: true)
        return { start: approved[:start] } if approved[:decisions].zero? && approved[:requests].zero?

        declined = run(approve: false)
        next unless one_decision?(approved, declined) && same_calls?(approved[:start], declined[:start])

        return { start: approved[:start], approved: approved[:ending], declined: declined[:ending] }
      end
      raise CannotRecord, "The model did not reach one decision the same way twice in #{TRIES} tries."
    end

    # Splits a run's replies at the point where a person had to decide.
    def run(approve:)
      decisions = 0
      approver = ->(_) { approve.tap { decisions += 1 } }
      result = RepairRequest.new(@message, building: Building.load, approver:, model: @model).call
      replies = [{ json: result.triage }, *agent_replies(result.messages)]
      split = (replies.index { |reply| reply[:tool] == "book_contractor" } || replies.size) + 1

      { decisions:, requests: result.booking_requests, start: replies.take(split), ending: replies.drop(split) }
    end

    # The demo can play one decision. A blocked booking asks nobody, and a
    # second booking would need a second decision, so neither can be saved.
    def one_decision?(*runs)
      runs.all? { |run| run[:decisions] == 1 && run[:requests] == 1 }
    end

    def agent_replies(messages)
      messages.select { |message| message.role == :assistant }.map do |message|
        call = message.tool_calls&.values&.first
        call ? { tool: call.name, arguments: call.arguments.transform_keys(&:to_sym) } : { text: message.content }
      end
    end

    def same_calls?(one, other)
      one.drop(1) == other.drop(1)
    end
  end
end
