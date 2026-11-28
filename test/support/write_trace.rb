# Analysis-only: with WRITE_TRACE=1, records every SQL write to the ledger
# tables together with the app code that issued it, so the full list of
# write paths can be read from a test run. Off by default.
module WriteTrace
  TABLES = %w[
    entries transactions trades valuations taggings transfers rejected_transfers
    data_enrichments active_storage_attachments accounts categories merchants tags
  ].freeze
  WRITE_SQL = /\A\s*(?:WITH\b.*?\)\s*)?(INSERT\s+INTO|UPDATE|DELETE\s+FROM)\s+"?(#{TABLES.join("|")})"?[\s(]/im

  @rows = Hash.new { |h, k| h[k] = { count: 0, tests: [] } }
  @current_test = nil

  class << self
    attr_accessor :current_test
    attr_reader :rows

    def enabled?
      ENV["WRITE_TRACE"] == "1"
    end

    def record(sql)
      match = WRITE_SQL.match(sql)
      return unless match

      app_root = Rails.root.to_s
      frames = caller_locations.filter_map do |loc|
        path = loc.absolute_path || loc.path
        next unless path&.start_with?(app_root)

        rel = path.delete_prefix("#{app_root}/")
        next unless rel.start_with?("app/", "lib/")

        "#{rel}:#{loc.lineno}:#{loc.label}"
      end
      return if frames.empty?

      op = match[1].split.first.upcase
      key = [ match[2].downcase, op, frames.first, frames.last ]
      row = @rows[key]
      row[:count] += 1
      row[:chain] ||= frames.uniq.first(12)
      row[:tests] << current_test if current_test && row[:tests].size < 3 && !row[:tests].include?(current_test)
    end

    def dump(tag)
      return if @rows.empty?

      dir = Rails.root.join("tmp/write_trace")
      FileUtils.mkdir_p(dir)
      data = @rows.map do |(table, op, writer, entry), v|
        { table:, op:, writer:, entry:, count: v[:count], chain: v[:chain], tests: v[:tests] }
      end
      File.write(dir.join("trace-#{Process.pid}.json"), JSON.pretty_generate(data))
    end
  end

  module TestHook
    def before_setup
      WriteTrace.current_test = "#{self.class.name}##{name}"
      super
    end
  end
end

if WriteTrace.enabled?
  ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
    next if payload[:cached] || payload[:name].to_s.start_with?("Fixture")

    WriteTrace.record(payload[:sql])
  end

  ActiveSupport::TestCase.prepend(WriteTrace::TestHook)
  ActiveSupport::TestCase.parallelize_teardown { |worker| WriteTrace.dump("w#{worker}") }
  at_exit { WriteTrace.dump("main") }
end
