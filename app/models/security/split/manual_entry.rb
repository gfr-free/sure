# A split someone enters by hand, as the holding drawer's form sends it. The
# terms follow ISO 20022's corporate-action quantity ratio (new to old): a
# 2-for-1 split is 2 new shares for 1 old, a 1-for-10 reverse split is 1 for 10.
# Fractional ratios such as 1.5 for 1 are entered as whole numbers (3 for 2),
# which is what Security::Split stores.
#
# Only a past or current ex-date is accepted: a split takes effect on its
# ex-date, and one announced for later is entered once it happens.
#
# Writes go through Security::Split's own write path, so a manual entry on a
# provider's ex-date replaces that provider row and every holder is rebuilt.
class Security::Split::ManualEntry
  include ActiveModel::Model
  include ActiveModel::Attributes

  attribute :ex_date, :date
  attribute :numerator, :integer
  attribute :denominator, :integer

  validates :ex_date, presence: true
  # Real splits stay far below this either way (a 1-for-1,000 reverse split
  # is already rare). The cap keeps a typo from scaling a large position past
  # what the qty columns hold, which would fail the rebuild of every holder.
  MAX_TERM = 10_000

  validates :numerator, :denominator, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_TERM }
  validate :ex_date_not_in_future
  validate :terms_are_whole_numbers
  validate :changes_the_share_count

  # Integer casting turns "2.5" into 2, so the raw input is kept as well: a
  # ratio is only accepted when it was typed as a whole number.
  def initialize(attributes = {})
    @raw_terms = attributes.to_h.with_indifferent_access.slice(:numerator, :denominator)
    super
  end

  def self.from_split(split)
    new(ex_date: split.ex_date, numerator: split.numerator, denominator: split.denominator)
  end

  # Records a new split, or replaces the one on that ex-date. Returns the row
  # that stands, or false when the entry is invalid.
  def record_for(security)
    return false unless valid?

    with_model_errors do
      Security::Split.record!(security: security, ex_date: ex_date, numerator: numerator, denominator: denominator, source: "manual")
    end
  end

  # Changes an existing manual row, a moved ex-date included.
  def revise(split)
    return false unless valid?

    with_model_errors do
      split.revise!(ex_date: ex_date, numerator: numerator, denominator: denominator, source: "manual")
    end
  end

  private
    attr_reader :raw_terms

    # The row's own validations (a taken ex-date, mostly) come back as this
    # entry's errors, so the form shows them like its own.
    def with_model_errors
      yield
    rescue ActiveRecord::RecordInvalid => e
      e.record.errors.each { |error| errors.add(error.attribute.in?(%i[ex_date numerator denominator]) ? error.attribute : :base, error.message) }
      false
    end

    def ex_date_not_in_future
      return if ex_date.blank? || ex_date <= Date.current

      errors.add(:ex_date, :in_future)
    end

    # Only what the numericality check let through: "2.5" reads as 2.
    def terms_are_whole_numbers
      raw_terms.each do |name, value|
        cast = public_send(name)
        next if cast.nil? || !cast.positive? || value.to_s.strip.match?(/\A\d+\z/)

        errors.add(name, :not_an_integer)
      end
    end

    def changes_the_share_count
      errors.add(:denominator, :other_than, count: numerator) if numerator.present? && numerator == denominator
    end
end
