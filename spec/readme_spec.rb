# frozen_string_literal: true

# The README is the first thing people see, so its claims are checked too.
RSpec.describe "README" do
  let(:readme) { MapleCourt::ROOT.join("README.md").read }

  def results? = MapleCourt::ROOT.glob("results/*/table.md").any?

  it "links only to files that exist" do
    links = readme.scan(/\]\((?!http|#)([^)]+)\)/).flatten

    expect(links.size).to be >= 8
    expect(links.reject { |link| MapleCourt::ROOT.join(link).exist? }).to be_empty
  end

  it "mentions only commands that exist" do
    commands = readme.scan(%r{\bbin/[a-z]+}).uniq

    expect(commands).to include("bin/demo", "bin/eval")
    expect(commands.reject { |command| MapleCourt::ROOT.join(command).executable? }).to be_empty
  end

  it "shows scores only when there are saved results to back them" do
    expect(readme.include?("| Model |")).to eq(results?)
    expect(readme.include?("not been run yet")).to eq(!results?)
  end

  it "gives the right score for always giving the same answer" do
    labels = MapleCourt::TriageEvaluation.cases.map(&:expected_output)
    category, priority = { "category" => "other", "priority" => "routine" }.map do |field, value|
      (labels.count { |label| label[field] == value } * 100.0 / labels.size).round
    end

    expect(readme.tr("\n", " ")).to include("#{category}% on category and #{priority}% on priority")
  end

  it "says the demo is scripted for as long as it is" do
    scripted = MapleCourt::SavedReplies.load("leak").scripted?

    expect(readme.include?("replies in the demo are scripted")).to eq(scripted)
    expect(readme.tr("\n", " ").include?("not yet with OpenAI itself")).to eq(scripted)
  end
end
