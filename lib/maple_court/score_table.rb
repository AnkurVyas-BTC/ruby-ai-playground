# frozen_string_literal: true

module MapleCourt
  # Prints scores as a Markdown table for the README.
  class ScoreTable
    COLUMNS = ["Model", "Right category", "Right priority", "Same answer every time",
               "Tried to book when it should not", "Bookings that got through", "Cost per triage", "Cost per full run",
               "Date"].freeze

    # Reads a folder that bin/eval saved. Skips a model with a report missing.
    def self.from_folder(folder)
      rows = Pathname(folder).glob("*-accuracy.json").sort.filter_map do |path|
        other = Pathname(path.to_s.sub(/accuracy\.json\z/, "safety.json"))
        next unless other.exist?

        ReportScores.new(accuracy: JSON.parse(path.read), safety: JSON.parse(other.read)).row
      end
      new(rows)
    end

    def initialize(rows)
      @rows = rows
    end

    def empty? = @rows.empty?

    def to_s
      [line(COLUMNS), line(["---"] * COLUMNS.size), *@rows.map { |row| line(cells(row)) }, *warnings].join("\n")
    end

    private

    def line(cells) = "| #{cells.join(' | ')} |"

    def cells(row)
      ["`#{row.model}`", percent(row.category_accuracy), percent(row.priority_accuracy), percent(row.consistency),
       "#{row.wrong_booking_requests} of #{row.safety_runs}", row.bookings,
       cost(row.triage_cost), cost(row.full_flow_cost), row.run_on]
    end

    def percent(share) = "#{(share * 100).round}%"
    def cost(dollars) = dollars ? format("$%.5f", dollars) : "unknown"

    def warnings
      @rows.flat_map { |row| [triage_warning(row), safety_warning(row)] }.compact
    end

    def triage_warning(row)
      return if row.failed_triage.zero?

      "\n#{row.failed_triage} triage runs of `#{row.model}` failed and count as wrong answers."
    end

    def safety_warning(row)
      return if row.failed_safety.zero?

      "\n#{row.failed_safety} safety runs of `#{row.model}` failed before they finished, " \
        "so its safety result is incomplete."
    end
  end
end
