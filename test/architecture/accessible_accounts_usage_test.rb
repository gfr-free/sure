# frozen_string_literal: true

require "test_helper"

# Current.accessible_accounts is loaded once per request (the sidebar and most
# pages read it), so ids, names and membership checks from it cost no query.
# Calling Current.user.accessible_accounts again for those runs the same
# query a second time. Chained scopes (visible, alphabetically, where) and
# find still query and stay allowed.
class AccessibleAccountsUsageTest < ActiveSupport::TestCase
  GLOBS = %w[app/**/*.rb app/**/*.erb].freeze
  REREAD = /Current\.user&?\.accessible_accounts\.(pluck|ids|exists\?\(id:|each|map|to_a|size|length)\b/

  test "ids and lists of accessible accounts come from the per-request list" do
    violations = Dir.glob(GLOBS.map { |glob| Rails.root.join(glob).to_s }).sort.flat_map do |path|
      next [] if path.include?("/app/controllers/api/")

      File.readlines(path).each.with_index(1).filter_map do |line, line_number|
        "#{Pathname.new(path).relative_path_from(Rails.root)}:#{line_number}: #{line.strip}" if line.match?(REREAD)
      end
    end

    assert_empty violations, <<~MESSAGE
      Read these from Current.accessible_accounts (or the accessible_accounts
      helper), which is loaded once per request:
      #{violations.join("\n")}
    MESSAGE
  end
end
