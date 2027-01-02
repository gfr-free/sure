# frozen_string_literal: true

require "test_helper"

# Fails when a method is defined in app/ or lib/ whose name appears nowhere
# else in the repository outside tests: no call, symbol, string, route, view
# or config mentions it, and no interpolated string ("sync_#{kind}") could
# build it. Tests do not count as callers, so a method only tests use is
# reported too. Names on the baseline are existing findings; after removing
# one, regenerate it with
#   UPDATE_BASELINE=1 bin/rails test test/architecture/unused_methods_test.rb
# A new finding means: call it, delete it, or (for a framework hook) add it
# to FRAMEWORK_HOOKS. Methods that call `super` override a library method and
# RuboCop `on_*` callbacks in lib/rubocop/ are hooks by construction.
class UnusedMethodsTest < ActiveSupport::TestCase
  BASELINE = Rails.root.join("test/architecture/baselines/unused_methods.txt")

  # Methods Ruby, Rails or a library calls by convention.
  FRAMEWORK_HOOKS = %w[
    initialize call perform to_s to_h to_param as_json to_partial_path inspect hash eql?
    method_missing respond_to_missing? changed_for_autosave? view_template before_render
    on_start
  ].freeze

  CORPUS_PATTERN = /\.(rb|erb|js|yml|yaml|jbuilder|rake|ru|json)\z/

  test "no new method is left without a caller" do
    unused = unused_method_names
    if ENV["UPDATE_BASELINE"]
      BASELINE.write("# Methods without a caller outside tests (see unused_methods_test.rb).\n" + unused.sort.map { |name, locations| "#{name} #{locations.map { |location| location.split(":").first }.uniq.join(' ')}\n" }.join)
    end

    # Name and file together, so a new method that only shares its name with
    # a baselined one (copied provider code) is still reported.
    baseline = BASELINE.readlines(chomp: true).reject { |line| line.blank? || line.start_with?("#") }
      .flat_map { |line| name, *files = line.split; files.map { |file| [ name, file ] } }.to_set

    new_unused = unused.filter_map do |name, locations|
      fresh = locations.reject { |location| baseline.include?([ name, location.split(":").first ]) }
      [ name, fresh ] if fresh.any?
    end
    assert_empty new_unused, <<~MESSAGE
      These methods have no caller outside tests. Call them, delete them, or (only for a framework hook) add them to FRAMEWORK_HOOKS:
      #{new_unused.map { |name, locations| "#{name}  #{locations.join(' ')}" }.join("\n")}
    MESSAGE
  end

  private
    def unused_method_names
      definitions.each_with_object({}) do |(name, locations), result|
        next if FRAMEWORK_HOOKS.include?(name) || !name.match?(/\A[a-z_][a-zA-Z0-9_]*[?!=]?\z/)

        bare = name.sub(/[?!=]\z/, "")
        next if word_counts[name] > locations.size || word_counts[bare] > locations.size
        next if interpolated_patterns.any? { |pattern| pattern.match?(name) || pattern.match?(bare) }

        result[name] = locations
      end
    end

    def definitions
      Dir[Rails.root.join("{app,lib}/**/*.rb")].reject { |path| path.include?("/lib/generators/") }
        .each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |path, result|
          queue = [ Prism.parse_file(path).value ]
          while (node = queue.shift)
            queue.concat(node.compact_child_nodes)
            next unless node.is_a?(Prism::DefNode)
            next if library_hook?(node, path)

            result[node.name.to_s] << "#{path.delete_prefix("#{Rails.root}/")}:#{node.location.start_line}"
          end
        end
    end

    def library_hook?(node, path)
      return true if path.include?("/lib/rubocop/") && node.name.to_s.start_with?("on_")

      queue = [ node.body ].compact
      while (child = queue.shift)
        return true if child.is_a?(Prism::SuperNode) || child.is_a?(Prism::ForwardingSuperNode)
        queue.concat(child.compact_child_nodes) unless child.is_a?(Prism::DefNode)
      end
      false
    end

    def corpus
      @corpus ||= `git -C #{Rails.root} ls-files`.split("\n")
        .select { |path| path.match?(CORPUS_PATTERN) || path.start_with?("bin/") }
        .reject { |path| path.start_with?("test/", "spec/") || path.include?("/locales/") }
        .filter_map { |path| File.read(Rails.root.join(path), encoding: "UTF-8") rescue nil }
    end

    def word_counts
      @word_counts ||= corpus.each_with_object(Hash.new(0)) do |source, counts|
        source.scan(/[A-Za-z_][A-Za-z0-9_]*[?!=]?/) do |word|
          counts[word] += 1
          counts[word.sub(/[?!=]\z/, "")] += 1 if word.match?(/[?!=]\z/)
        end
      end
    end

    def interpolated_patterns
      @interpolated_patterns ||= corpus.flat_map { |source| source.scan(/["'`]([^"'`\n]*#\{[^"'`\n]*)["'`]/).flatten }.uniq.filter_map do |literal|
        parts = literal.split(/#\{[^}]*\}/, -1)
        next if parts.join.length < 3

        Regexp.new("\\A#{parts.map { |part| Regexp.escape(part) }.join('\w+')}\\z")
      end
    end
end
