require "test_helper"
require "vips"

class ReceiptScan::QrReaderTest < ActiveSupport::TestCase
  include ReceiptQrHelper

  test "reads a QR code from a photo and keeps its line breaks" do
    require_qr_tools!
    payload = epc_payload

    assert_equal [ payload ], read(receipt_qr_png(payload), "image/png")
  end

  test "reads a GiroCode in Latin-1 as UTF-8" do
    require_qr_tools!
    payload = epc_payload(name: "Müller Demo GmbH").sub("\n1\n", "\n2\n")
    png = RQRCode::QRCode.new(payload.encode("ISO-8859-1").b, mode: :byte_8bit).as_png(size: 360).to_s

    assert_includes read(png, "image/png").first, "Müller Demo GmbH"
  end

  test "reads a phone photo that is stored sideways with an EXIF orientation" do
    require_qr_tools!
    payload = german_till_payload
    image = Vips::Image.new_from_buffer(receipt_qr_png(payload), "").colourspace(:srgb).rot(:d270)
    image = image.mutate { |mutable| mutable.set_type!(GObject::GINT_TYPE, "orientation", 6) }

    assert_equal [ payload ], read(image.jpegsave_buffer(Q: 95), "image/jpeg")
  end

  test "reads a QR code printed in a PDF" do
    require_qr_tools!(pdf: true)
    payload = german_till_payload

    assert_equal [ payload ], read(receipt_qr_pdf(payload), "application/pdf")
  end

  test "keeps a code on one page when another page has none" do
    require_qr_tools!
    payload = german_till_payload
    pages = [ receipt_qr_png(payload), file_fixture("square-placeholder.png").binread ].each_with_index.map do |data, index|
      DocumentFile::Page.new(number: index + 1, data:, content_type: "image/png")
    end
    DocumentFile.any_instance.stubs(:page_images).returns(pages)

    assert_equal [ payload ], read("%PDF-1.4", "application/pdf")
  end

  test "returns nothing for an image without a code or a file it can't decode" do
    assert_empty read(file_fixture("square-placeholder.png").binread, "image/png")
    assert_empty read("not an image", "image/jpeg")
    assert_empty read("%PDF-1.4 broken", "application/pdf")
  end

  test "returns nothing when zbar is not installed" do
    ReceiptScan::ExternalCommand.stubs(:available?).with("zbarimg").returns(false)

    assert_empty read(receipt_qr_png("BCD"), "image/png")
  end

  test "commands run without the app's environment and are stopped at the time limit" do
    ENV["RECEIPT_TEST_SECRET"] = "secret"
    output, status = ReceiptScan::ExternalCommand.run("sh", "-c", "echo \"[$RECEIPT_TEST_SECRET]\"", timeout: 5, chdir: Dir.tmpdir)
    assert_equal "[]\n", output
    assert_equal 0, status

    assert_raises(ReceiptScan::ExternalCommand::TimeoutError) do
      ReceiptScan::ExternalCommand.run("sleep", "5", timeout: 0.2, chdir: Dir.tmpdir)
    end

    assert_raises(ReceiptScan::ExternalCommand::Error) do
      ReceiptScan::ExternalCommand.run("sh", "-c", "kill -9 $$", timeout: 5, chdir: Dir.tmpdir)
    end
  ensure
    ENV.delete("RECEIPT_TEST_SECRET")
  end

  private
    def read(data, content_type)
      ReceiptScan::QrReader.read(DocumentFile.new(data, content_type:, filename: "receipt"))
    end
end
