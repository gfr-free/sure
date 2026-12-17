# Fetches a family's benchmark prices (and the rate into the family's
# currency) right after the family picks it, so the portfolio chart can draw
# the comparison before the daily market data import runs.
class BenchmarkPricesImportJob < ApplicationJob
  queue_as :medium_priority

  def perform(family)
    Portfolio::Benchmark.import_prices!(family)
  end
end
