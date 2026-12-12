# frozen_string_literal: true

require "json"
# This is RubyLLM's helper for tests. It is used outside them on purpose: it
# swaps only the model's replies, so the demo runs the same agents, tools and
# approvals as a live run, with no API key and no cost.
require "ruby_llm/test_helper"

module MapleCourt
  # Technique: running an agent offline.
  #
  # Each file in scenarios/ holds a tenant's message and the replies to play
  # back. Files say whether a person wrote the replies ("scripted") or a real
  # model gave them ("recorded").
  #
  # The replies apply to the whole process, so this suits a command line or a
  # test, never a running web server.
  class SavedReplies
    include RubyLLM::TestHelper

    FOLDER = ROOT.join("scenarios")

    class UnknownScenario < StandardError; end

    def self.names
      FOLDER.glob("*.json").map { |path| path.basename(".json").to_s }.sort
    end

    def self.load(name)
      return read(FOLDER.join("#{name}.json")) if names.include?(name)

      raise UnknownScenario, "There is no scenario called #{name}. Try one of: #{names.join(', ')}."
    end

    def self.read(path)
      new(JSON.parse(File.read(path), symbolize_names: true))
    end

    # Goes back to calling the real model.
    def self.stop
      RubyLLM::TestHelper::Script.clear
    end

    def initialize(data)
      @data = data
    end

    def message = @data[:message]
    def source = @data[:source]
    def model = @data[:model]
    def recorded_on = @data[:recorded_on]
    def note = @data[:note]
    def scripted? = source == "scripted"

    def label
      origin = scripted? ? "scripted replies" : "replies saved from #{model} on #{recorded_on}"
      "Replaying #{origin}. No API key used."
    end

    # Queues the replies up to the point where a person has to decide.
    def start
      queue(@data[:start])
    end

    # Queues what the model says next, now that a person has decided.
    def decided(approved)
      queue(@data[approved ? :approved : :declined])
    end

    private

    def queue(replies)
      return unless replies

      stub_replies(*replies.map { |reply| build(reply) })
    end

    def build(reply)
      case reply
      in { json: } then JSON.generate(json)
      in { tool:, arguments: } then tool_call(tool, **arguments)
      in { text: } then text
      end
    end
  end
end
