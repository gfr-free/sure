# Finds the website of each of a family's provider merchants that has none, so a logo can be
# generated from it.
class Ai::Generations::EnhanceMerchants < Ai::Generation
  feature :enhance_merchants
  prompt "enhance_merchants"
  schema_name "enhance_provider_merchants"
  batch :merchants
  merge :merchants, by: :merchant_id
  required :merchant_id
  aliases merchants: %w[results], merchant_id: %w[id], business_url: %w[url website]
  blank_item { _1[:business_url].nil? }

  # The website field and the list it sits in, under every name the aliases accept.
  URL_KEYS = %w[business_url url website].freeze
  LIST_KEYS = %w[merchants results].freeze

  # merchants: [{ id:, name: }]
  def initialize(merchants:, family:)
    super(family:)
    @merchants = merchants
  end

  def prompt_locals = { merchants: items }

  # A merchant answered with no website field at all (a json_object route may leave it out) was
  # not judged, unlike an explicit null: it is dropped here, so it counts as unanswered.
  def coerce(json)
    super(without_unjudged_answers(json))
  end

  # A merchant listed twice keeps the answer that has a website, whichever comes first.
  def merge_values(values)
    answers = values.flat_map { Array(_1[:merchants]) }
    { merchants: answers.group_by { _1[:merchant_id] }.values.map { |same| same.find { _1[:business_url].present? } || same.last } }
  end

  def schema
    {
      type: "object",
      properties: {
        merchants: {
          type: "array",
          description: "An array of merchant website detections",
          items: {
            type: "object",
            properties: {
              merchant_id: { type: "string", description: "The internal ID of the merchant", enum: items.map { _1[:id].to_s } },
              business_url: { type: %w[string null], description: "The website URL of the business, or `null` if uncertain" }
            },
            required: %w[merchant_id business_url],
            additionalProperties: false
          }
        }
      },
      required: %w[merchants],
      additionalProperties: false
    }
  end

  private
    def without_unjudged_answers(json)
      return judged(json) if json.is_a?(Array)
      return json unless json.is_a?(Hash)

      json.to_h { |key, value| [ key, LIST_KEYS.include?(key.to_s) && value.is_a?(Array) ? judged(value) : value ] }
    end

    def judged(answers)
      answers.reject { |answer| answer.is_a?(Hash) && answer.keys.none? { URL_KEYS.include?(_1.to_s) } }
    end
end
