require "open3"
require "tmpdir"
require "vips"

# Reads the text of a receipt photo or a scanned PDF with Tesseract, without AI.
#
# The pages come from DocumentFile: a PDF's first pages rendered by its hardened pdftoppm, a
# photo as its cleaned copy (upright, resized, without metadata). Each page, an image Sure wrote
# itself, is turned grey, its contrast stretched and its size set to one Tesseract reads well.
# Tesseract runs with a time limit and an empty environment, so no secret ever reaches it.
#
# Tesseract is optional: without it, or without a usable language pack, `available?` is false
# and receipts are read by the other stages.
class ReceiptScan::Ocr
  class Error < StandardError
    attr_reader :code

    def initialize(code)
      @code = code
      super(code)
    end
  end

  Result = Data.define(:text, :confidence)

  # English is the fallback everywhere; German ships in the official image too. A language from
  # the user's locale is added when its pack is installed.
  DEFAULT_LANGUAGES = %w[eng deu].freeze
  LOCALE_LANGUAGES = {
    "ca" => "cat", "de" => "deu", "en" => "eng", "es" => "spa", "fr" => "fra", "id" => "ind", "it" => "ita",
    "nl" => "nld", "pl" => "pol", "pt" => "por", "pt-BR" => "por", "ru" => "rus", "sv" => "swe", "tr" => "tur",
    "uk" => "ukr", "zh-CN" => "chi_sim", "zh-TW" => "chi_tra", "ja" => "jpn", "ko" => "kor"
  }.freeze

  MAX_PAGES = 3
  # Tesseract reads best at roughly 300 dpi; a receipt photo is about this size.
  MIN_LONG_SIDE = 1600
  MAX_LONG_SIDE = 4000
  COMMAND_TIMEOUT = 30
  # Pages after this many seconds are left unread, so one file can't hold a worker for minutes.
  TIME_BUDGET = 90
  # A single column of text lines keeps "TOTAL ... 12.30" on one line, where the automatic layout
  # often splits a receipt's label and amount into two blocks.
  PAGE_SEGMENTATION_MODE = "4"
  # What tesseract reports is cached per process; a failed probe is retried sooner.
  PROBE_TTL = 1.hour
  FAILED_PROBE_TTL = 1.minute
  MAX_PAGE_TEXT_LENGTH = 20_000
  PAGE_LOADERS = { "image/png" => :pngload_buffer, "image/jpeg" => :jpegload_buffer }.freeze

  class << self
    def available?(locale: nil) = languages(locale:).any?

    # The installed language packs to read with, e.g. ["eng", "deu", "fra"] for a French locale
    # when the French pack is installed.
    def languages(locale: nil)
      wanted = DEFAULT_LANGUAGES + [ LOCALE_LANGUAGES[locale.to_s] || LOCALE_LANGUAGES[locale.to_s.split("-").first] ].compact
      wanted.uniq & installed_languages
    end

    def installed_languages
      probe(:languages) do
        stdout, _stderr, status = run("tesseract", "--list-langs", timeout: 10)
        status.success? ? stdout.lines.drop(1).map(&:strip).reject(&:blank?) : nil
      end || []
    end

    def reset_cache! = @probes = {}

    # Runs a program without the app's environment and kills it, with any child processes, once
    # the time is up.
    def run(*command, timeout: COMMAND_TIMEOUT)
      env = { "PATH" => "/usr/local/bin:/usr/bin:/bin", "OMP_THREAD_LIMIT" => "1" }
      env["TESSDATA_PREFIX"] = ENV["TESSDATA_PREFIX"] if ENV["TESSDATA_PREFIX"].present?

      Open3.popen3(env, *command, unsetenv_others: true, pgroup: true) do |stdin, stdout, stderr, wait|
        stdin.close
        out = Thread.new { stdout.read }
        err = Thread.new { stderr.read }
        unless wait.join(timeout)
          begin
            Process.kill("KILL", -wait.pid)
          rescue Errno::ESRCH
            nil
          end
          wait.join
          # The readers see end of file once the process group is gone.
          [ out, err ].each { _1.join(5) }
          raise Error, "ocr_timeout"
        end
        [ out.value.to_s, err.value.to_s, wait.value ]
      end
    rescue Errno::ENOENT
      raise Error, "ocr_unavailable"
    end

    private
      # The block returns nil when the probe failed.
      def probe(key)
        @probes ||= {}
        cached = @probes[key]
        return cached[:value] if cached && cached[:expires_at] > Time.current

        value = begin
          yield
        rescue Error
          nil
        end
        @probes[key] = { value:, expires_at: Time.current + (value.nil? ? FAILED_PROBE_TTL : PROBE_TTL) }
        value
      end
  end

  def initialize(locale: nil)
    @languages = self.class.languages(locale:)
  end

  # file: a DocumentFile. Raises Error, or DocumentFile::Error for a file it can't render.
  def read(file)
    raise Error, "ocr_unavailable" if languages.empty?

    deadline = monotonic_now + TIME_BUDGET
    pages = file.page_images(pages: 1..MAX_PAGES)
    read = []
    Dir.mktmpdir("receipt-ocr") do |dir|
      pages.each do |page|
        # Later pages only get the time left; the first is always read in full, so a slow scan
        # still yields something.
        timeout = read.empty? ? COMMAND_TIMEOUT : (deadline - monotonic_now).clamp(0, COMMAND_TIMEOUT)
        break if timeout <= 0

        path = File.join(dir, "page-#{page.number}.png")
        begin
          prepare(page, path)
          read << recognize(path, timeout:)
        rescue Error, Vips::Error
          # A later page that can't be read leaves the pages read before it.
          raise if read.empty?

          break
        end
      end
    end
    result_for(read)
  rescue Vips::Error
    raise Error, "unreadable_image"
  end

  private
    attr_reader :languages

    def prepare(page, path)
      # Only the loader for the type DocumentFile wrote, never one libvips picks from the bytes.
      loader = PAGE_LOADERS.fetch(page.content_type) { raise Error, "unreadable_image" }
      image = Vips::Image.public_send(loader, page.data)
      image = image.flatten(background: 255) if image.has_alpha?
      image = image.colourspace(:b_w)
      image = image.extract_band(0) if image.bands > 1
      image = resize(stretch_contrast(image))
      image.cast(:uchar).pngsave(path)
    end

    # Spreads the darkest and brightest percent over the full range, which lifts faded thermal
    # paper and photos taken in poor light.
    def stretch_contrast(image)
      low = image.percent(1)
      high = image.percent(99)
      return image if high - low < 16 || (low.zero? && high >= 255)

      ((image - low) * (255.0 / (high - low))).cast(:uchar)
    end

    def resize(image)
      long_side = [ image.width, image.height ].max
      scale = if long_side < MIN_LONG_SIDE
        [ MIN_LONG_SIDE.to_f / long_side, 3.0 ].min
      elsif long_side > MAX_LONG_SIDE
        MAX_LONG_SIDE.to_f / long_side
      end
      scale ? image.resize(scale) : image
    end

    def recognize(path, timeout:)
      stdout, _stderr, status = self.class.run("tesseract", path, "stdout", "-l", languages.join("+"),
                                               "--psm", PAGE_SEGMENTATION_MODE, "tsv", timeout:)
      raise Error, "ocr_failed" unless status.success?

      parse_tsv(stdout)
    end

    # Tesseract's TSV has one row per word with its block, paragraph and line; the words of one
    # line are joined back with single spaces.
    def parse_tsv(tsv)
      lines = {}
      confidences = []
      tsv.each_line.drop(1).each do |row|
        cols = row.chomp.split("\t", 12)
        next unless cols.length == 12 && cols[0] == "5"

        word = cols[11].to_s.strip
        next if word.empty?

        confidence = cols[10].to_f
        confidences << confidence if confidence >= 0
        (lines[cols[1..4]] ||= []) << word
      end

      { text: lines.values.map { _1.join(" ") }.join("\n"), confidences: }
    end

    def result_for(pages)
      confidences = pages.flat_map { _1[:confidences] }
      text = ReceiptScan::Ocr::TextCleanup.call(pages.map { _1[:text].first(MAX_PAGE_TEXT_LENGTH) }.join("\n"))
      confidence = confidences.any? ? (confidences.sum / confidences.size / 100.0).round(2) : 0.0
      Result.new(text:, confidence:)
    end

    def monotonic_now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
end
