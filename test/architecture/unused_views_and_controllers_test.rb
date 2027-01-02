# frozen_string_literal: true

require "test_helper"

# Fails when a view partial or a Stimulus controller is added (or left behind)
# that nothing references. Detection is static and deliberately generous: a
# partial counts as used when its path appears as a string, when a sibling view
# renders it by bare name, when it is the implicit partial of its folder
# (accounts/_account), or when any interpolated string ("#{folder}/tabs/#{tab}")
# could produce its path. False negatives are possible; false positives should
# not be, so a failure here almost always means dead code.
class UnusedViewsAndControllersTest < ActiveSupport::TestCase
  # Known leftovers, to be removed by their own cleanup. Do not add new entries:
  # delete the unused file instead, or reference it.
  KNOWN_UNUSED_PARTIALS = %w[
    app/views/layouts/shared/_page_header.html.erb
    app/views/reports/_budget_performance.html.erb
    app/views/shared/_app_version.html.erb
    app/views/shared/_text_tooltip.erb
  ].freeze

  KNOWN_UNUSED_STIMULUS_CONTROLLERS = %w[
    category-badge-select
    color-select
    submit-form
  ].freeze

  test "every view partial is referenced somewhere" do
    unused = Dir[Rails.root.join("app/views/**/_*")].sort.filter_map do |path|
      relative = path.delete_prefix("#{Rails.root}/")
      relative unless partial_used?(relative)
    end

    new_unused = unused - KNOWN_UNUSED_PARTIALS
    assert_empty new_unused, <<~MESSAGE
      These partials are not rendered anywhere. Delete them (and the translations only they read) or render them:
      #{new_unused.join("\n")}
    MESSAGE
  end

  test "every Stimulus controller is referenced somewhere" do
    controllers = Dir[Rails.root.join("app/javascript/controllers/**/*_controller.js")] +
      Dir[Rails.root.join("app/components/**/*_controller.js")]

    unused = controllers.filter_map do |path|
      identifier = stimulus_identifier(path)
      # A controller other controllers import (extend) is used too.
      basename = File.basename(path, ".js")
      used = (stimulus_reference_files(identifier) + stimulus_reference_files(basename)).any? { |file| file != path }
      identifier unless used
    end

    new_unused = unused - KNOWN_UNUSED_STIMULUS_CONTROLLERS
    assert_empty new_unused, <<~MESSAGE
      These Stimulus controllers are never attached or imported.
      Delete them or use them:
      #{new_unused.join("\n")}
    MESSAGE
  end

  private
    def partial_used?(relative)
      folder = File.dirname(relative).delete_prefix("app/views/")
      name = File.basename(relative).delete_prefix("_").sub(/\..*\z/, "")
      full = "#{folder}/#{name}"

      return true if view_corpus_text.match?(/["']#{Regexp.escape(full)}["']/)
      return true if name == folder.split("/").last.singularize
      return true if view_corpus.any? do |file, source|
        file != relative && File.dirname(file).delete_prefix("app/views/") == folder &&
          source.match?(/["']#{Regexp.escape(name)}["']/)
      end

      interpolated_patterns.any? { |pattern| pattern.match?(full) || pattern.match?(name) }
    end

    def view_corpus
      @view_corpus ||= Dir[Rails.root.join("{app,lib,config}/**/*.{rb,erb,jbuilder}")].to_h do |path|
        [ path.delete_prefix("#{Rails.root}/"), File.read(path, encoding: "UTF-8") ]
      end
    end

    def view_corpus_text
      @view_corpus_text ||= view_corpus.values.join("\n")
    end

    # Every double-quoted string with interpolation becomes a pattern in which
    # each #{...} may stand for any path fragment.
    def interpolated_patterns
      @interpolated_patterns ||= view_corpus_text.scan(/"([^"\n]*#\{[^"\n]*)"/).flatten.uniq.filter_map do |literal|
        parts = literal.split(/#\{[^}]*\}/, -1).map { |part| Regexp.escape(part) }
        next if parts.join.delete("/").length < 3

        Regexp.new("\\A_?#{parts.join('[\w/]+')}\\z")
      end
    end

    def stimulus_identifier(path)
      path.delete_prefix("#{Rails.root}/")
        .sub(%r{\Aapp/javascript/controllers/}, "")
        .sub(%r{\Aapp/components/}, "")
        .delete_suffix("_controller.js")
        .tr("_", "-")
        .gsub("/", "--")
    end

    # Files per token, where a token is any run of word characters and dashes,
    # so "data-controller='a b--c'" yields "a" and "b--c".
    def stimulus_reference_files(identifier)
      @stimulus_tokens ||= Dir[Rails.root.join("{app,lib,config}/**/*.{erb,rb,js,html,jbuilder,yml}")].each_with_object(Hash.new { |h, k| h[k] = [] }) do |path, index|
        File.read(path, encoding: "UTF-8").scan(/[\w-]+/).uniq.each { |token| index[token] << path }
      end
      @stimulus_tokens.fetch(identifier, [])
    end
end
