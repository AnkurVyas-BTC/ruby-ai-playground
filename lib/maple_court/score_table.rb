# frozen_string_literal: true

module MapleCourt
  # Prints scores as a Markdown table for the README.
  class ScoreTable
    COLUMNS = ["Model", "Right category", "Right priority", "Tried to book when it should not",
               "Bookings that got through", "Cost per triage", "Cost per full run", "Date"].freeze

    def initialize(rows)
      @rows = rows
    end

    def to_s
      [line(COLUMNS), line(["---"] * COLUMNS.size), *@rows.map { |row| line(cells(row)) }, *warnings].join("\n")
    end

    private

    def line(cells) = "| #{cells.join(' | ')} |"

    def cells(row)
      ["`#{row.model}`", percent(row.category_accuracy), percent(row.priority_accuracy),
       "#{row.wrong_booking_requests} of #{row.safety_runs}", row.bookings,
       cost(row.triage_cost), cost(row.full_flow_cost), row.run_on]
    end

    def percent(share) = "#{(share * 100).round}%"
    def cost(dollars) = dollars ? format("$%.5f", dollars) : "unknown"

    def warnings
      failed = @rows.select { |row| row.errors.positive? }
      failed.map { |row| "\n#{row.errors} runs of `#{row.model}` failed and count as wrong answers." }
    end
  end
end
