# frozen_string_literal: true

module MapleCourt
  # Prints a run as it happens. Knows about the screen, not about agents.
  class DemoOutput
    HEADINGS = {
      triage: "1. Triage (structured output)",
      lookup: "2. Look up (tool calls)",
      approval: "3. Approve (guardrail)",
      reply: "4. Reply (agent)"
    }.freeze
    WIDTH = 76

    def initialize(output, color:)
      @output = output
      @color = color
      @shown = []
    end

    def line(text = "") = @output.puts(text)

    def tenant(message)
      line
      indent("Tenant: \"#{message}\"", by: 0)
    end

    def step(name, details)
      say_nothing_booked if name == :reply && !@shown.include?(:approval)
      heading(name)
      send(name, details)
    end

    def question(text)
      heading(:approval)
      @output.print("   #{text} ")
      @output.flush
    end

    private

    # Prints a heading only when the step changes, however many details follow.
    def heading(name)
      return if @shown.last == name

      @shown << name
      line
      line(@color ? "\e[1m#{HEADINGS.fetch(name)}\e[0m" : HEADINGS.fetch(name))
    end

    def say_nothing_booked
      heading(:approval)
      indent("No booking requested.")
    end

    def triage(details)
      indent("#{details['category']}, #{details['priority']}")
      indent(details["summary"])
    end

    def lookup(details)
      result = details[:result]
      return indent("#{details[:tool]}: #{result[:error]}") if result.is_a?(Hash) && result[:error]

      send(details[:tool], result)
    end

    def look_up_flat(flat)
      indent("Flat #{flat[:number]}: #{flat[:tenant]}, #{open_repairs(flat)}")
    end

    def open_repairs(flat)
      return "no repairs booked" if flat[:open_repairs].empty?

      flat[:open_repairs].map { |repair| "#{repair[:contractor]} booked for #{repair[:visit]}" }.join("; ")
    end

    def find_contractor(contractors)
      contractors.each do |contractor|
        price = Building.dollars(contractor[:price])
        indent("#{contractor[:name]}: #{price}. #{contractor[:available]}.")
      end
    end

    def search_rules(rules)
      rules.each { |rule| indent("Rule: #{rule[:title]}") }
    end

    def approval(details)
      text = { approved: "Approved.", declined: "Declined.", blocked: "Blocked: #{details[:reason]}" }
      indent(text.fetch(details[:outcome]))
    end

    def reply(text)
      text.to_s.each_line { |paragraph| indent(paragraph.strip) }
    end

    def indent(text, by: 3)
      text.to_s.gsub(/(.{1,#{WIDTH}})(\s+|\z)/, "\\1\n").each_line { |part| line((" " * by) + part.chomp) }
    end
  end
end
