# frozen_string_literal: true

require "test_helper"

# A route whose controller has no matching action only fails when someone
# requests it, with AbstractController::ActionNotFound. Route blocks are often
# copied from another provider, so a member route can outlive its action or
# never get one. A route counts as served when the controller has a public
# method of that name or a template for it; a route naming a public helper
# that is not meant as an action still passes.
class RoutesHaveActionsTest < ActiveSupport::TestCase
  # Controllers served by gems that define their actions outside app/.
  EXTERNAL_CONTROLLER_PREFIXES = %w[action_mailbox/ active_storage/ doorkeeper/ rails/ turbo/].freeze
  # LookbooksController gets its actions from Lookbook::PreviewController.
  EXTERNAL_CONTROLLERS = %w[lookbooks].freeze

  test "every app route points to an action its controller defines" do
    Rails.application.eager_load!

    missing = Rails.application.routes.routes.filter_map do |route|
      controller = route.defaults[:controller]
      action = route.defaults[:action]
      next if controller.blank? || action.blank?
      next if EXTERNAL_CONTROLLERS.include?(controller)
      next if EXTERNAL_CONTROLLER_PREFIXES.any? { |prefix| controller.start_with?(prefix) }

      klass = "#{controller.camelize}Controller".safe_constantize
      next "#{controller}##{action} (no controller)" if klass.nil?
      next if klass.action_methods.include?(action)
      next if klass.new.lookup_context.exists?(action, klass._prefixes, false)

      "#{controller}##{action}"
    end

    assert_empty missing.uniq, "Routes without a controller action:\n#{missing.uniq.join("\n")}"
  end
end
