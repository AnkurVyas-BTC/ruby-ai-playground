# frozen_string_literal: true

# Answers HTTP requests the way OpenAI does, so RubyLLM's real OpenAI code
# runs. stub_replies skips that code, which hides differences such as tool
# arguments arriving with String keys.
module OpenAIWire
  URL = "https://api.openai.com/v1/responses"

  def self.included(base)
    base.before { RubyLLM.config.openai_api_key = "test-key" }
    base.after { RubyLLM.config.openai_api_key = nil }
  end

  JSON_HEADERS = { "Content-Type" => "application/json" }.freeze

  def openai_replies(*replies)
    stub_request(:post, URL)
      .to_return(*replies.map { |reply| { body: JSON.generate(envelope(reply)), headers: JSON_HEADERS } })
  end

  def openai_fails(status, message)
    stub_request(:post, URL).to_return(status:, body: JSON.generate(error: { message: }), headers: JSON_HEADERS)
  end

  def sent_bodies
    WebMock::RequestRegistry.instance.requested_signatures.hash.keys.map { |request| JSON.parse(request.body) }
  end

  def wire_text(text)
    { type: "message", id: "msg_#{SecureRandom.hex(4)}", role: "assistant", status: "completed",
      content: [{ type: "output_text", text:, annotations: [] }] }
  end

  def wire_call(name, **arguments)
    { type: "function_call", id: "fc_#{SecureRandom.hex(4)}", call_id: "call_#{SecureRandom.hex(4)}",
      status: "completed", name: name.to_s, arguments: JSON.generate(arguments) }
  end

  private

  def envelope(item)
    { id: "resp_#{SecureRandom.hex(4)}", object: "response", status: "completed", model: "gpt-6-luna",
      output: [item], usage: { input_tokens: 100, output_tokens: 20, total_tokens: 120 } }
  end
end
