# frozen_string_literal: true

module MapleCourt
  # The bin/eval command. Costs money, so it checks everything it can and asks
  # before the first request, and keeps each report the moment it is finished.
  class EvalCommand
    def initialize(argv, input: $stdin, output: $stdout, env: ENV, folder: ROOT.join("results"), repetitions: 3)
      @argv = argv
      @models = argv.empty? ? Scorecard::MODELS : argv
      @input = input
      @output = output
      @env = env
      @results = folder
      @scorecard = Scorecard.new(models: @models, repetitions:)
    end

    # Returns the exit status.
    def run
      return rebuild_table(@argv[1]) if @argv.first == "--table"

      problem = find_problem
      return finish(problem, 1) if problem
      return finish("Nothing was run.", 0) unless confirmed?

      score
    rescue Scorecard::Stopped => e
      finish("\n#{e.message}\n#{what_was_saved}", 1)
    rescue Interrupt
      finish("\nStopped. #{what_was_saved}", 130)
    end

    private

    def score
      rows = @scorecard.run(progress: method(:show_progress)) { |model, name, report| save("#{model}-#{name}", report) }
      table = ScoreTable.new(rows).to_s
      folder.join("table.md").write("#{table}\n")
      finish("\n#{table}\n\nSaved in #{folder}", 0)
    end

    def rebuild_table(path)
      table = ScoreTable.from_folder(path.to_s)
      return finish("No finished scores in #{path}. Give a folder such as results/2026-12-20-1830.", 1) if table.empty?

      finish(table, 0)
    end

    def find_problem
      return "Set OPENAI_API_KEY first. Scoring calls real models." if @env["OPENAI_API_KEY"].to_s.empty?

      @models.each { |model| RubyLLM.models.find(model, provider: :openai) }
      nil
    rescue RubyLLM::ModelNotFoundError => e
      e.message
    end

    def confirmed?
      cost = @scorecard.cost_estimate
      @output.puts "Models: #{@models.join(', ')}"
      @output.puts "About #{@scorecard.request_estimate} requests on your OpenAI key."
      @output.puts "Rough cost: #{cost ? format('$%.2f', cost) : 'unknown'}. Reasoning models can cost more."
      @output.print "Continue? [y/N] "
      @input.gets.to_s.strip.match?(/\Ay(es)?\z/i)
    end

    # Rewrites one line on a terminal. Stays quiet in a log file.
    def show_progress(text)
      @output.print("\r\e[K#{text}") if @output.tty?
    end

    def save(name, report)
      folder.join("#{name}.json").write("#{JSON.pretty_generate(report)}\n")
    end

    # Made only when there is something to put in it, and never reused.
    def folder
      @folder ||= begin
        name = Time.now.strftime("%Y-%m-%d-%H%M")
        taken = @results.glob("#{name}*").size
        @results.join(taken.zero? ? name : "#{name}-#{taken + 1}").tap(&:mkpath)
      end
    end

    def what_was_saved = @folder ? "Finished reports are in #{@folder}" : "Nothing was saved."

    def finish(text, status)
      @output.puts(text)
      status
    end
  end
end
