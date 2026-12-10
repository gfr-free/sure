# frozen_string_literal: true

require "test_helper"

# Fails when a new copy of a sizeable code fragment appears in app/ or lib/.
# Ruby files are parsed with Prism; ERB views are first compiled the way
# Rails compiles them, so copied markup counts too. Two fragments are copies
# when their source is identical apart from whitespace and the fragment has
# at least MIN_MASS syntax nodes. Only the largest copy is reported, not every
# fragment inside it.
#
# Existing copies, including the fragments inside a larger copy, are frozen
# in the baseline with how many there are; a new copy, or another copy of a
# known one, fails. Keeping the inner fragments means that changing one copy
# of a known duplicate (so the outer copies differ) does not fail. After merging copies,
# regenerate with
#   UPDATE_BASELINE=1 bin/rails test test/architecture/duplicate_code_test.rb
class DuplicateCodeTest < ActiveSupport::TestCase
  MIN_MASS = 60
  BASELINE = Rails.root.join("test/architecture/baselines/duplicate_code.txt")
  FRAGMENT_NODES = [ Prism::DefNode, Prism::BlockNode, Prism::IfNode, Prism::CallNode, Prism::StatementsNode ].freeze

  test "no new copy of a code fragment" do
    groups = duplicate_groups
    if ENV["UPDATE_BASELINE"]
      BASELINE.write("# Known duplicate fragments: digest, copies, locations (see duplicate_code_test.rb).\n" +
        groups.sort.map { |digest, entries| "#{digest} #{entries.size} #{entries.map(&:first).uniq.join(' ')}\n" }.join)
    end

    known = BASELINE.readlines(chomp: true).reject { |line| line.blank? || line.start_with?("#") }
      .to_h { |line| digest, count = line.split; [ digest, count.to_i ] }

    grown = largest_only(groups.select { |digest, entries| entries.size > known.fetch(digest, 1) })
    assert_empty grown, <<~MESSAGE
      New copies of existing code. Extract a shared method, partial, component or concern instead of copying:
      #{grown.values.map { |entries| entries.map { |file, line, _, _| "#{file}:#{line}" }.join("  ") }.join("\n")}
    MESSAGE
  end

  private
    def duplicate_groups
      fragments = Hash.new { |hash, key| hash[key] = [] }

      source_files.each do |path|
        relative = path.delete_prefix("#{Rails.root}/")
        source = File.read(path, encoding: "UTF-8")
        source = ActionView::Template::Handlers::ERB::Erubi.new(source).src if path.end_with?(".erb")
        result = Prism.parse(source)
        next unless result.success?

        collect(result.value, relative, fragments)
      end

      fragments.transform_values { |entries| entries.uniq { |entry| entry.first(3) } }.select { |_, entries| entries.size > 1 }
    end

    def source_files
      Dir[Rails.root.join("{app,lib}/**/*.{rb,erb}")].reject { |path| path.include?("/lib/generators/") }
    end

    # Returns the node's mass and records it when it is a fragment worth comparing.
    def collect(node, file, fragments)
      mass = 1 + node.compact_child_nodes.sum { |child| collect(child, file, fragments) }
      if mass >= MIN_MASS && FRAGMENT_NODES.any? { |type| node.is_a?(type) }
        digest = Digest::SHA1.hexdigest(fragment_text(node).gsub(/\s+/, " "))[0, 16]
        fragments[digest] << [ file, node.location.start_line, node.location.end_line, mass ]
      end
      mass
    end

    # A node's source plus the bodies of heredocs inside it: Prism's slice of a
    # heredoc covers only its opening (<<~SQL), not the text below it.
    def fragment_text(node)
      heredoc_bodies = []
      stack = [ node ]
      while (current = stack.shift)
        if heredoc?(current)
          heredoc_bodies << (current.is_a?(Prism::StringNode) ? current.content_loc.slice : current.parts.map(&:slice).join)
        end
        stack.concat(current.compact_child_nodes)
      end
      ([ node.slice ] + heredoc_bodies).join("\n")
    end

    def heredoc?(node)
      (node.is_a?(Prism::StringNode) || node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::XStringNode) || node.is_a?(Prism::InterpolatedXStringNode)) &&
        node.opening_loc&.slice&.start_with?("<<")
    end

    # Drops groups whose every copy sits inside a copy from a larger group.
    def largest_only(groups)
      all = groups.values.flatten(1)
      groups.reject do |_, entries|
        entries.all? do |file, first, last, mass|
          all.any? { |other_file, other_first, other_last, other_mass| other_file == file && other_mass > mass && other_first <= first && other_last >= last }
        end
      end
    end
end
