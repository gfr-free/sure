require "test_helper"

class ReceiptScan::OcrTest < ActiveSupport::TestCase
  include ReceiptPdfHelper

  TSV_HEADER = "level\tpage_num\tblock_num\tpar_num\tline_num\tword_num\tleft\ttop\twidth\theight\tconf\ttext\n"

  setup do
    ReceiptScan::Ocr.reset_cache!
  end

  teardown do
    ReceiptScan::Ocr.reset_cache!
  end

  test "uses English and German plus the locale's pack when installed" do
    ReceiptScan::Ocr.stubs(:installed_languages).returns(%w[deu eng fra osd])

    assert_equal %w[eng deu], ReceiptScan::Ocr.languages
    assert_equal %w[eng deu fra], ReceiptScan::Ocr.languages(locale: "fr")
    assert_equal %w[eng deu], ReceiptScan::Ocr.languages(locale: "es")
    assert ReceiptScan::Ocr.available?
  end

  test "is unavailable without tesseract or without a usable language pack" do
    ReceiptScan::Ocr.stubs(:run).raises(ReceiptScan::Ocr::Error.new("ocr_unavailable"))
    assert_equal [], ReceiptScan::Ocr.installed_languages
    assert_not ReceiptScan::Ocr.available?

    ReceiptScan::Ocr.reset_cache!
    ReceiptScan::Ocr.unstub(:run)
    ReceiptScan::Ocr.stubs(:run).returns([ "List of available languages (1):\nosd\n", "", stub(success?: true) ])
    assert_equal %w[osd], ReceiptScan::Ocr.installed_languages
    assert_not ReceiptScan::Ocr.available?
  end

  test "a failed probe is retried after a minute, a successful one is kept" do
    ReceiptScan::Ocr.expects(:run).with("tesseract", "--list-langs", timeout: 10).twice
                .raises(ReceiptScan::Ocr::Error.new("ocr_timeout")).then
                .returns([ "List of available languages (2):\ndeu\neng\n", "", stub(success?: true) ])

    assert_equal [], ReceiptScan::Ocr.installed_languages
    assert_equal [], ReceiptScan::Ocr.installed_languages
    travel 2.minutes do
      assert_equal %w[deu eng], ReceiptScan::Ocr.installed_languages
      assert_equal %w[deu eng], ReceiptScan::Ocr.installed_languages
    end
  end

  test "joins the words of each line and averages the word confidence" do
    ReceiptScan::Ocr.stubs(:installed_languages).returns(%w[deu eng])
    tsv = TSV_HEADER + [
      "1\t1\t0\t0\t0\t0\t0\t0\t100\t100\t-1\t",
      "5\t1\t1\t1\t1\t1\t0\t0\t10\t10\t96\tCORNER",
      "5\t1\t1\t1\t2\t1\t0\t0\t10\t10\t90\tTOTAL",
      "5\t1\t1\t1\t2\t2\t0\t0\t10\t10\t80\tUSD",
      "5\t1\t1\t1\t2\t3\t0\t0\t10\t10\t70\t12.3O",
      "5\t1\t1\t1\t2\t4\t0\t0\t10\t10\t-1\t "
    ].join("\n")
    ReceiptScan::Ocr.expects(:run).with { |*args, **| args.first == "tesseract" && args.include?("eng+deu") && args.include?("tsv") }
                .returns([ tsv, "", stub(success?: true) ])

    result = ReceiptScan::Ocr.new.read(photo_file(file_fixture("square-placeholder.png").binread))

    assert_equal "CORNER\nTOTAL USD 12.30", result.text
    assert_equal 0.84, result.confidence
  end

  test "a file DocumentFile can't render is never handed to tesseract" do
    ReceiptScan::Ocr.stubs(:installed_languages).returns(%w[eng])
    ReceiptScan::Ocr.expects(:run).never

    assert_raises(DocumentFile::Error) { ReceiptScan::Ocr.new.read(photo_file("not an image")) }
    assert_raises(DocumentFile::Error) { ReceiptScan::Ocr.new.read(DocumentFile.new("%PDF-1.4 broken")) }
  end

  test "later pages only get the time left in the budget, and a page cut off keeps the ones read" do
    ReceiptScan::Ocr.stubs(:installed_languages).returns(%w[eng])
    page = DocumentFile::Page.new(number: 1, data: file_fixture("square-placeholder.png").binread, content_type: "image/png")
    DocumentFile.any_instance.stubs(:page_images).returns([ page, page.with(number: 2) ])
    ocr = ReceiptScan::Ocr.new
    ocr.stubs(:monotonic_now).returns(0, 80, 80)
    ocr.expects(:recognize).with(anything, timeout: ReceiptScan::Ocr::COMMAND_TIMEOUT).returns({ text: "TOTAL 4.70", confidences: [ 90.0 ] })
    ocr.expects(:recognize).with(anything, timeout: 10).raises(ReceiptScan::Ocr::Error.new("ocr_timeout"))

    result = ocr.read(DocumentFile.new("%PDF-1.4"))

    assert_equal "TOTAL 4.70", result.text
    assert_equal 0.9, result.confidence
  end

  test "a later page that fails keeps the pages read before it" do
    ReceiptScan::Ocr.stubs(:installed_languages).returns(%w[eng])
    page = DocumentFile::Page.new(number: 1, data: file_fixture("square-placeholder.png").binread, content_type: "image/png")
    DocumentFile.any_instance.stubs(:page_images).returns([ page, page.with(number: 2, data: "broken"), page.with(number: 3) ])
    ocr = ReceiptScan::Ocr.new
    ocr.expects(:recognize).once.returns({ text: "TOTAL 4.70", confidences: [ 90.0 ] })

    assert_equal "TOTAL 4.70", ocr.read(DocumentFile.new("%PDF-1.4")).text
  end

  test "a page of a type DocumentFile doesn't write is never decoded" do
    ReceiptScan::Ocr.stubs(:installed_languages).returns(%w[eng])
    page = DocumentFile::Page.new(number: 1, data: "<svg/>", content_type: "image/svg+xml")
    DocumentFile.any_instance.stubs(:page_images).returns([ page ])
    Vips::Image.expects(:new_from_buffer).never

    error = assert_raises(ReceiptScan::Ocr::Error) { ReceiptScan::Ocr.new.read(DocumentFile.new("%PDF-1.4")) }
    assert_equal "unreadable_image", error.code
  end

  test "programs run without the app's environment" do
    ENV["RECEIPT_OCR_TEST_SECRET"] = "do-not-leak"
    stdout, _stderr, status = ReceiptScan::Ocr.run("env")

    assert status.success?
    assert_no_match(/do-not-leak/, stdout)
    assert_match(/OMP_THREAD_LIMIT=1/, stdout)
  ensure
    ENV.delete("RECEIPT_OCR_TEST_SECRET")
  end

  test "a program that runs too long is stopped" do
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    error = assert_raises(ReceiptScan::Ocr::Error) { ReceiptScan::Ocr.run("sleep", "10", timeout: 0.2) }

    assert_equal "ocr_timeout", error.code
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 5
  end

  test "a missing program reads as unavailable" do
    error = assert_raises(ReceiptScan::Ocr::Error) { ReceiptScan::Ocr.run("sure-no-such-ocr-program") }
    assert_equal "ocr_unavailable", error.code
  end

  test "reads a photo of a receipt with the installed tesseract" do
    require_ocr!

    date = Date.current - 3
    photo = receipt_photo([ "CORNER GROCER", "1 Main Street", "Bread 3.50", "Milk 1.20", "TOTAL USD 4.70",
                            "Date #{date.iso8601} 14:05" ])

    result = ReceiptScan::Ocr.new.read(photo_file(photo))
    fields = ReceiptScan::TextParser.parse(result.text, currency_hint: "USD")

    assert_equal BigDecimal("4.70"), fields.dig("amount", :value)
    assert_equal date, fields.dig("date", :value)
    assert_operator result.confidence, :>, 0.5
  end

  test "reads a scanned PDF with the installed tesseract" do
    require_ocr!

    date = Date.current - 5
    image = Vips::Image.new_from_buffer(receipt_photo([ "Rechnung", "Gesamtbetrag 19,99 EUR", "Rechnungsdatum #{date.strftime('%d.%m.%Y')}" ]), "")
    scan = Tempfile.create([ "scan", ".png" ]) do |file|
      image.pngsave(file.path)
      image_pdf(file.path)
    end

    result = ReceiptScan::Ocr.new(locale: "de").read(DocumentFile.new(scan))
    fields = ReceiptScan::TextParser.parse(result.text, currency_hint: "EUR")

    assert_equal BigDecimal("19.99"), fields.dig("amount", :value)
    assert_equal date, fields.dig("date", :value)
  end

  private
    # Skips without Tesseract locally; fails in CI, which installs it, so a broken probe can't
    # silently skip these tests there.
    def require_ocr!
      return if (%w[deu eng] - ReceiptScan::Ocr.installed_languages).empty?

      message = "tesseract with English and German not installed"
      ENV["RECEIPT_TOOLS_REQUIRED"].present? ? flunk(message) : skip(message)
    end

    def photo_file(data)
      DocumentFile.new(data, content_type: "image/png", filename: "photo.png")
    end

    # A grey photo-like PNG of the lines, rendered with libvips.
    def receipt_photo(lines)
      text = Vips::Image.text(lines.join("\n"), font: "DejaVu Sans Mono 24", dpi: 150)
      canvas = text.embed(60, 60, text.width + 120, text.height + 120)
      ((canvas * -0.7) + 230).cast(:uchar).pngsave_buffer
    end

    # A PDF whose only content is the image, like a scan without a text layer.
    # libvips cannot write PDF, so the pixels go in as an uncompressed grey image.
    def image_pdf(png_path)
      image = Vips::Image.new_from_file(png_path).extract_band(0)
      pixels = image.write_to_memory
      width, height = image.width, image.height
      content = "q #{width} 0 0 #{height} 0 0 cm /Im1 Do Q"
      objects = [
        "<< /Type /Catalog /Pages 2 0 R >>",
        "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 #{width} #{height}] /Contents 4 0 R /Resources << /XObject << /Im1 5 0 R >> >> >>",
        "<< /Length #{content.bytesize} >>\nstream\n#{content}\nendstream",
        "<< /Type /XObject /Subtype /Image /Width #{width} /Height #{height} /ColorSpace /DeviceGray /BitsPerComponent 8 /Length #{pixels.bytesize} >>\nstream\n".b + pixels + "\nendstream".b
      ]
      pdf = "%PDF-1.4\n".b
      offsets = objects.each_with_index.map do |object, index|
        offset = pdf.bytesize
        pdf << "#{index + 1} 0 obj\n".b << object.b << "\nendobj\n".b
        offset
      end
      xref = pdf.bytesize
      pdf << "xref\n0 #{objects.size + 1}\n0000000000 65535 f \n".b
      offsets.each { |offset| pdf << format("%010d 00000 n \n", offset).b }
      pdf << "trailer\n<< /Size #{objects.size + 1} /Root 1 0 R >>\nstartxref\n#{xref}\n%%EOF\n".b
      pdf
    end
end
