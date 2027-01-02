# frozen_string_literal: true

require "test_helper"

# Fails when a new test repeats the body of another test word for word
# (whitespace aside). Such a copy either checks the same thing twice or tests
# a second class with copied code; both are better served by one test or a
# shared module in test/support. Bodies shorter than MIN_LENGTH characters are
# ignored, since tiny assertions repeat naturally.
#
# Existing copies are frozen in the baseline; after merging them, regenerate it with
#   UPDATE_BASELINE=1 bin/rails test test/architecture/duplicate_tests_test.rb
class DuplicateTestsTest < ActiveSupport::TestCase
  MIN_LENGTH = 80
  BASELINE = Rails.root.join("test/architecture/baselines/duplicate_tests.txt")

  test "no test repeats another test's body" do
    groups = duplicate_bodies
    if ENV["UPDATE_BASELINE"]
      BASELINE.write("# Known duplicate test bodies: digest, copies, files (see duplicate_tests_test.rb).\n" +
        groups.sort.map { |digest, locations| "#{digest} #{locations.size} #{locations.map { |location| location.split(":").first }.uniq.join(' ')}\n" }.join)
    end

    known = BASELINE.readlines(chomp: true).reject { |line| line.blank? || line.start_with?("#") }
      .to_h { |line| digest, count = line.split; [ digest, count.to_i ] }

    grown = groups.select { |digest, locations| locations.size > known.fetch(digest, 1) }
    assert_empty grown, <<~MESSAGE
      These tests repeat another test's body. Keep one, or move the shared checks into a module under test/support:
      #{grown.values.map { |locations| locations.join("  ") }.join("\n")}
    MESSAGE
  end

  private
    def duplicate_bodies
      bodies = Hash.new { |hash, key| hash[key] = [] }

      Dir[Rails.root.join("test/**/*_test.rb")].each do |path|
        relative = path.delete_prefix("#{Rails.root}/")
        queue = [ Prism.parse_file(path).value ]
        while (node = queue.shift)
          queue.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::CallNode) && node.name == :test && node.receiver.nil? && node.block&.body

          body = node.block.body.slice.gsub(/\s+/, " ")
          next if body.length < MIN_LENGTH

          bodies[Digest::SHA1.hexdigest(body)[0, 16]] << "#{relative}:#{node.location.start_line}"
        end
      end

      bodies.transform_values(&:uniq).select { |_, locations| locations.size > 1 }
    end
end
