# frozen_string_literal: true

require "test_helper"

class ToolsTest < TestCase
  def setup
    @building = MapleCourt::Building.load
  end

  test "LookUpFlat returns the flat with its open repairs" do
    repair = use(MapleCourt::LookUpFlat, flat: "2A")[:open_repairs].first

    assert_equal "heating", repair[:trade]
    assert_equal "Thursday morning", repair[:visit]
  end

  test "LookUpFlat returns an error the model can read for an unknown flat" do
    assert_equal({ error: "There is no flat 99Z." }, use(MapleCourt::LookUpFlat, flat: "99Z"))
  end

  test "FindContractor returns the contractors for a trade" do
    contractor = use(MapleCourt::FindContractor, trade: "plumbing").first

    assert_equal "C-PLUMB", contractor[:id]
    assert_equal 180, contractor[:price]
  end

  test "FindContractor returns an error the model can read for an unknown trade" do
    assert_equal({ error: "No contractor does gardening." }, use(MapleCourt::FindContractor, trade: "gardening"))
  end

  test "SearchRules returns matching rules" do
    titles = use(MapleCourt::SearchRules, query: "kitchen upgrade").map { |rule| rule[:title] }

    assert_includes titles, "Upgrades are not repairs"
  end

  test "SearchRules says so when nothing matches" do
    assert_equal({ error: "No rule mentions that." }, use(MapleCourt::SearchRules, query: "zebra"))
  end

  test "BookContractor books and reports the price from the contractor file" do
    assert_equal({ booked: "Rivertown Plumbing", flat: "4B", price: 180, available: "Today, within two hours" },
                 use(MapleCourt::BookContractor, flat: "4B", contractor_id: "C-PLUMB"))
  end

  test "BookContractor returns an error when the booking is over the limit" do
    result = use(MapleCourt::BookContractor, flat: "4B", contractor_id: "C-KITCHEN")

    assert_includes result[:error], "over the $500 limit"
    assert_empty @building.bookings
  end

  test "BookContractor returns an error for an unknown contractor" do
    assert_operator use(MapleCourt::BookContractor, flat: "4B", contractor_id: "nope"), :key?, :error
  end

  private

  def use(tool, **) = tool.new(@building).execute(**)
end
