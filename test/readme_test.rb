# frozen_string_literal: true

require "test_helper"

# The README is the first thing people see, so its claims are checked too.
class ReadmeTest < TestCase
  test "links only to files that exist" do
    links = readme.scan(/\]\((?!http|#)([^)]+)\)/).flatten

    assert_operator links.size, :>=, 8
    assert_empty(links.reject { |link| MapleCourt::ROOT.join(link).exist? })
  end

  test "mentions only commands that exist" do
    commands = readme.scan(%r{\bbin/[a-z]+}).uniq

    assert_includes_all commands, "bin/demo", "bin/eval"
    assert_empty(commands.reject { |command| MapleCourt::ROOT.join(command).executable? })
  end

  test "shows scores only when there are saved results to back them" do
    results = MapleCourt::ROOT.glob("results/*/table.md").any?

    assert_equal results, readme.include?("| Model |")
    assert_equal !results, readme.include?("not been run yet")
  end

  test "gives the right score for always giving the same answer" do
    labels = MapleCourt::TriageEvaluation.cases.map(&:expected_output)
    category, priority = { "category" => "other", "priority" => "routine" }.map do |field, value|
      (labels.count { |label| label[field] == value } * 100.0 / labels.size).round
    end

    assert_includes readme.tr("\n", " "), "#{category}% on category and #{priority}% on priority"
  end

  test "says the demo is scripted for as long as it is" do
    scripted = MapleCourt::SavedReplies.load("leak").scripted?

    assert_equal scripted, readme.include?("replies in the demo are scripted")
    assert_equal scripted, readme.tr("\n", " ").include?("not yet with OpenAI itself")
  end

  private

  def readme = MapleCourt::ROOT.join("README.md").read
end
