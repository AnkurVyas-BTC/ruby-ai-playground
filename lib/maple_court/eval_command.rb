# frozen_string_literal: true

module MapleCourt
  # The bin/eval command. Costs money, so it checks everything it can and asks
  # before the first request.
  class EvalCommand
    def initialize(argv, input: $stdin, output: $stdout, env: ENV, folder: ROOT.join("results"), repetitions: 3)
      @models = argv.empty? ? Scorecard::MODELS : argv
      @input = input
      @output = output
      @env = env
      @folder = folder.join(Date.today.iso8601)
      @scorecard = Scorecard.new(models: @models, repetitions:)
    end

    # Returns the exit status.
    def run
      problem = find_problem
      return finish(problem, 1) if problem
      return finish("Nothing was run.", 0) unless confirmed?

      table = Scorecard.to_markdown(@scorecard.run { |model, reports| save(model, reports) })
      @folder.join("table.md").write("#{table}\n")
      finish("\n#{table}\n\nSaved in #{@folder}", 0)
    rescue Interrupt
      finish("\nStopped. Models that finished are saved in #{@folder}", 130)
    end

    private

    def find_problem
      return "Set OPENAI_API_KEY first. Scoring calls real models." if @env["OPENAI_API_KEY"].to_s.empty?
      return "#{@folder} already exists. Move it first, so earlier results are never lost." if @folder.exist?

      @models.each { |model| RubyLLM.models.find(model) }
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

    def save(model, reports)
      @folder.mkpath
      reports.each { |name, report| report.save(@folder.join("#{model}-#{name}.json").to_s) }
    end

    def finish(text, status)
      @output.puts(text)
      status
    end
  end
end
