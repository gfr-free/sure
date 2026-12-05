# The user turn both bill setup suggesters (OpenAI and Anthropic) send: the
# charge history, the family's category names and, when reconfiguring, the
# bill's current settings. Includers provide charges, categories and
# current_config.
module Provider::BillSetupPrompt
  private
    def user_message
      message = +"CHARGE HISTORY (date amount description):\n"
      message << charges.map { |charge| "- #{charge[:date]} #{charge[:amount]} #{charge[:name]}" }.join("\n")
      message << "\n\nAVAILABLE CATEGORIES: #{categories.join(", ")}"
      message << "\n\nCURRENT CONFIGURATION:\n#{current_config.to_json}" if current_config.present?
      message
    end
end
