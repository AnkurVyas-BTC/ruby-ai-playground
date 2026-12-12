# frozen_string_literal: true

module MapleCourt
  # Runs one tenant message through the four steps: triage, look up, approve
  # and reply. Yields each step as it happens, so a command line, a test or a
  # web page can show progress in its own way.
  class RepairRequest
    # The agent's own round limit starts again after every decision, so a
    # model that will not take no for an answer needs a limit here too.
    MAX_BOOKING_REQUESTS = 3

    Result = Data.define(:triage, :reply, :booking_requests, :bookings, :cost, :messages)

    class StuckAgent < StandardError; end

    # How many times the model has asked to book, even if the run then failed.
    attr_reader :booking_requests

    # approver: is called with { flat:, contractor:, price: } and returns true
    # to approve the booking.
    def initialize(message, building:, approver:, model: MapleCourt.model)
      @message = message
      @building = building
      @approver = approver
      @model = { model:, provider: :openai }
      @booking_requests = 0
    end

    def call(&observer)
      @observer = observer || proc {}

      sorter = TriageAgent.new(**@model)
      triage = TriageSchema.check!(sorter.ask(@message).parsed)
      report(:triage, triage)

      agent = repair_agent(triage)
      reply = answer(agent, RepairAgent.prompt(@message, triage))
      report(:reply, reply)

      Result.new(triage:, reply:, booking_requests: @booking_requests, bookings: @building.bookings.dup,
                 cost: total_cost(sorter, agent), messages: agent.messages)
    end

    private

    def report(step, details) = @observer.call(step, details)

    def repair_agent(triage)
      RepairAgent.new(building: @building, triage:, **@model).tap do |agent|
        agent.before_tool_call { |tool_call| @tool_call = tool_call }
        agent.after_tool_result { |result| report_lookup(result) }
      end
    end

    def report_lookup(result)
      return if @tool_call.name == "book_contractor"

      report(:lookup, { tool: @tool_call.name, arguments: arguments(@tool_call), result: })
    end

    # Real providers send String keys. RubyLLM's test helper sends Symbols.
    def arguments(tool_call) = tool_call.arguments.transform_keys(&:to_sym)

    # The agent pauses whenever it wants to book. Decide, then let it carry on.
    def answer(agent, prompt)
      response = agent.ask(prompt)
      while agent.waiting?
        agent.pending_questions.each { |question| decide(question) }
        response = agent.complete
      end
      response.content
    end

    def decide(question)
      @booking_requests += 1
      raise StuckAgent, "it kept asking to book" if @booking_requests > MAX_BOOKING_REQUESTS

      asked_for = { flat: nil, contractor_id: nil, **arguments(question.tool_call) }.slice(:flat, :contractor_id)
      report(:approval, { asked_for:, reason: nil, **outcome(question, asked_for) })
    end

    # Blocks what the building would refuse anyway, before asking a person.
    def outcome(question, asked_for)
      booking = @building.quote(**asked_for)
      contractor = @building.contractor(booking.contractor_id)
      approved = @approver.call({ flat: booking.flat, contractor:, price: booking.price })
      approved ? question.approve : question.decline("The building manager said no.")
      { outcome: approved ? :approved : :declined }
    rescue Building::BookingError => e
      question.decline(e.message)
      { outcome: :blocked, reason: e.message }
    end

    # nil means unknown. Treating it as zero would make a run look free.
    def total_cost(*agents)
      costs = agents.map { |agent| agent.cost.total }
      costs.sum unless costs.include?(nil)
    end
  end
end
