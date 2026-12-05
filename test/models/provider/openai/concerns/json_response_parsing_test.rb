require "test_helper"

class Provider::Openai::Concerns::JsonResponseParsingTest < ActiveSupport::TestCase
  class Parser
    include Provider::Openai::Concerns::JsonResponseParsing

    def parse(raw) = parse_json_flexibly(raw)

    private
      def json_root_key = "merchants"
  end

  setup { @parser = Parser.new }

  test "parses clean JSON and treats a blank answer as empty" do
    assert_equal({ "merchants" => [] }, @parser.parse('{"merchants": []}'))
    assert_equal({}, @parser.parse(""))
  end

  test "takes the last closed code fence" do
    raw = "First try:\n```json\n{\"merchants\": [1]}\n```\nFixed:\n```json\n{\"merchants\": [2]}\n```"
    assert_equal({ "merchants" => [ 2 ] }, @parser.parse(raw))
  end

  test "reads an unclosed code fence" do
    assert_equal({ "merchants" => [ 3 ] }, @parser.parse("Here you go:\n```json\n{\"merchants\": [3]}"))
  end

  test "keeps what follows a think block, or the block itself when it is cut off" do
    assert_equal({ "merchants" => [ 4 ] }, @parser.parse("<think>hmm {\"x\": 1}</think>\n{\"merchants\": [4]}"))
    assert_equal({ "merchants" => [ 5 ] }, @parser.parse("<think>reasoning... {\"merchants\": [5]}"))
  end

  test "finds the object that starts with the root key inside prose" do
    assert_equal({ "merchants" => [ 6 ] }, @parser.parse("Result: {\"merchants\": [6]} -- done"))
  end

  test "raises the includer's error class when nothing parses" do
    assert_raises(Provider::Openai::ResponseFormatError) { @parser.parse("no json here") }
  end
end
