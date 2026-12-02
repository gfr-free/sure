# Security prices are shared across families and written in bulk with
# upsert_all, which skips validations, so the sign rule the model validates is
# repeated in the database. Added NOT VALID: it holds for every new or changed
# row, and rows already stored are left as they are.
#
# Trades get no constraint: Postgres checks a NOT VALID constraint on every
# new row version, so the update_all calls that move trades between securities
# (Security::Merger, Holding#remap_security!) would fail on a trade stored
# before the rules. Every trade writer goes through the model's validations,
# which test/integration/investment_value_rules_test.rb keeps true.
class AddInvestmentValueCheckConstraints < ActiveRecord::Migration[8.1]
  def change
    add_check_constraint :security_prices, "price >= 0", name: "chk_security_prices_price_non_negative", validate: false
  end
end
