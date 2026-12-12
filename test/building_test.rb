# frozen_string_literal: true

require "test_helper"

class BuildingTest < TestCase
  def setup
    @building = MapleCourt::Building.load
  end

  test "finds a flat whatever the letter case" do
    assert_equal "4B", @building.flat("4b")[:number]
    assert_nil @building.flat("99Z")
  end

  test "lists contractors for a trade" do
    assert_equal(["C-PLUMB"], @building.contractors("plumbing").map { |contractor| contractor[:id] })
    assert_equal [], @building.contractors("gardening")
  end

  test "finds rules by word and returns none for no match" do
    refute_empty @building.rules("upgrade")
    assert_equal [], @building.rules("zebra")
  end

  test "finds rules by short words and plurals" do
    assert_equal ["Pets"], rule_titles("cat")
    assert_equal ["Pets"], rule_titles("dogs")
    assert_equal ["Lost keys"], rule_titles("a lost key")
  end

  test "ignores filler words when searching rules" do
    assert_equal [], @building.rules("who is it for and can you")
  end

  test "books at the price in the contractor file" do
    assert_equal 180, @building.book(flat: "4B", contractor_id: "C-PLUMB").price
    assert_equal 1, @building.bookings.size
  end

  test "quotes a booking without making it" do
    quote = @building.quote(flat: "4b", contractor_id: "c-plumb")

    assert_equal ["4B", "C-PLUMB", 180], [quote.flat, quote.contractor_id, quote.price]
    assert_empty @building.bookings
  end

  test "refuses a booking above the limit" do
    error = assert_raises(MapleCourt::Building::BookingError) { @building.book(flat: "4B", contractor_id: "C-KITCHEN") }

    assert_includes error.message, "$5,000 is over the $500 limit"
    assert_empty @building.bookings
  end

  test "refuses an unknown flat or contractor" do
    no_flat = assert_raises(MapleCourt::Building::BookingError) { @building.book(flat: "99Z", contractor_id: "C-PLUMB") }
    nobody = assert_raises(MapleCourt::Building::BookingError) { @building.book(flat: "4B", contractor_id: "nope") }

    assert_equal "There is no flat 99Z.", no_flat.message
    assert_equal "There is no contractor nope.", nobody.message
  end

  test "keeps bookings separate between buildings" do
    @building.book(flat: "4B", contractor_id: "C-PLUMB")

    assert_empty MapleCourt::Building.load.bookings
  end

  private

  def rule_titles(query) = @building.rules(query).map { |rule| rule[:title] }
end
