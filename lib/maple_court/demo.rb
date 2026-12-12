# frozen_string_literal: true

require "optparse"

module MapleCourt
  # The bin/demo command. Replays saved replies unless asked to run live.
  class Demo
    MODEL_ERRORS = [RubyLLM::Error, RubyLLM::ConfigurationError, RubyLLM::ToolRoundLimitError,
                    RubyLLM::ModelNotFoundError, RepairRequest::StuckAgent, TriageSchema::Invalid,
                    JSON::ParserError, Faraday::Error].freeze

    def initialize(argv, input: $stdin, output: $stdout, env: ENV)
      @argv = argv.dup
      @options = {}
      @input = input
      @output = output
      @env = env
      @screen = DemoOutput.new(output, color: output.tty? && !env.key?("NO_COLOR"))
    end

    # Returns the exit status.
    def run
      parser.parse!(@argv)
      perform
    rescue OptionParser::ParseError => e
      fail_with(e.message, parser.help)
    rescue SavedReplies::UnknownScenario => e
      fail_with(e.message)
    rescue *MODEL_ERRORS => e
      fail_with("", "The model could not finish: #{e.message.lines.first.to_s.strip}")
    rescue Interrupt
      130
    end

    private

    def perform
      return show(parser.help) if @options[:help]
      return show(SavedReplies.names) if @options[:list]

      play(SavedReplies.load(@argv.first || "leak"))
    end

    def parser
      OptionParser.new do |options|
        options.banner = "Usage: bin/demo [SCENARIO] [--live]\n\nScenarios: #{SavedReplies.names.join(', ')}\n\n"
        options.on("--live", "Call a real OpenAI model with your own key") { @options[:live] = true }
        options.on("--list", "List the scenarios") { @options[:list] = true }
        options.on("-h", "--help", "Show this help") { @options[:help] = true }
      end
    end

    def play(scenario)
      return fail_with("Set OPENAI_API_KEY to run live, or leave out --live to run for free.") unless ready?

      @options[:live] ? play_live(scenario) : play_saved(scenario)
      0
    end

    def ready? = !@options[:live] || !@env["OPENAI_API_KEY"].to_s.empty?

    def play_live(scenario)
      @screen.line("Calling #{MapleCourt.model} with your OpenAI key. This costs money.")
      answer(scenario.message, method(:approved?), MapleCourt.model)
    end

    def play_saved(scenario)
      @screen.line("#{scenario.label} Run with --live to call a real model.")
      @screen.line(scenario.note) if scenario.note

      scenario.start
      answer(scenario.message, ->(request) { approved?(request).tap { |yes| scenario.decided(yes) } }, DEFAULT_MODEL)
    ensure
      SavedReplies.stop
    end

    def answer(message, approver, model)
      @screen.tenant(message)
      request = RepairRequest.new(message, building: Building.load, approver:, model:)
      request.call { |step, details| @screen.step(step, details) }
    end

    # Anything other than a clear yes means no, including no input at all.
    def approved?(request)
      price = Building.dollars(request[:price])
      @screen.question("Book #{request[:contractor][:name]} for flat #{request[:flat]}, #{price}? [y/N]")
      reply = @input.gets
      @screen.line(reply.to_s.strip) unless reply && @input.tty?
      reply.to_s.strip.match?(/\Ay(es)?\z/i)
    end

    def show(text)
      @output.puts(text)
      0
    end

    def fail_with(*lines)
      @output.puts(lines)
      1
    end
  end
end
