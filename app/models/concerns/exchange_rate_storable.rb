# The manual exchange rate a transaction or trade keeps in its extra jsonb
# column. The setter stores what it cannot parse together with an invalid
# flag, so the form can show the error instead of dropping the input.
#
# Including classes define a private exchange_rate_applies?, which says
# whether the stored rate is used at all for the row's currencies.
module ExchangeRateStorable
  extend ActiveSupport::Concern

  included do
    validate :exchange_rate_must_be_valid
  end

  def exchange_rate
    extra&.dig("exchange_rate")
  end

  # The stored exchange rate as a number, read the way Money#exchange_to reads
  # it (to_d), or nil when the app would not use it: none is stored, it is not
  # a positive number that survives the conversion to Float, or
  # exchange_rate_applies? is false. The API and the data export read this,
  # so a malformed value written straight into extra, or an extra that is not
  # a hash, cannot break them.
  def numeric_exchange_rate
    return nil unless extra.is_a?(Hash)

    value = extra["exchange_rate"]
    return nil unless value.is_a?(Numeric) || value.is_a?(String)
    return nil unless exchange_rate_applies?

    rate = value.to_d.to_f
    rate if rate.finite? && rate.positive?
  end

  def exchange_rate=(value)
    if value.blank?
      self.extra = (extra || {}).merge("exchange_rate" => nil, "exchange_rate_invalid" => false)
    else
      begin
        normalized_value = Float(value)
        raise ArgumentError unless normalized_value.finite?

        self.extra = (extra || {}).merge("exchange_rate" => normalized_value, "exchange_rate_invalid" => false)
      rescue ArgumentError, TypeError
        self.extra = (extra || {}).merge("exchange_rate" => value, "exchange_rate_invalid" => true)
      end
    end
  end

  private
    def exchange_rate_must_be_valid
      if extra&.dig("exchange_rate_invalid")
        errors.add(:exchange_rate, "must be a number")
      elsif exchange_rate.present?
        numeric_rate = Float(exchange_rate) rescue nil
        if numeric_rate.nil? || !numeric_rate.finite? || numeric_rate <= 0
          errors.add(:exchange_rate, "must be greater than 0")
        end
      end
    end
end
