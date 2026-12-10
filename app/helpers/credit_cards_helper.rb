module CreditCardsHelper
  def credit_card_day_of_month_options
    (1..31).map { |day| [ localized_ordinal(day), day ] }
  end
end
