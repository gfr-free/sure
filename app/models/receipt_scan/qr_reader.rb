require "base64"
require "tmpdir"

# Finds the QR codes on a receipt photo or PDF and returns their contents.
#
# The pages come from DocumentFile: a PDF's first pages rendered by its hardened pdftoppm, a
# photo as its cleaned copy (upright, resized, without metadata). zbarimg reads only those
# images, which Sure wrote itself, so its own image loaders never parse an upload.
class ReceiptScan::QrReader
  MAX_PAGES = 3
  MAX_CODES = 10
  TIMEOUT = 20

  def self.available? = ReceiptScan::ExternalCommand.available?("zbarimg")

  def self.read(file) = new(file).read

  # file: a DocumentFile
  def initialize(file)
    @file = file
  end

  # The decoded text of each QR code, in the order zbar found them.
  def read
    return [] unless self.class.available?

    pages = @file.page_images(pages: 1..MAX_PAGES)
    Dir.mktmpdir("receipt-qr") do |dir|
      names = pages.map do |page|
        File.binwrite(File.join(dir, page.filename), page.data)
        page.filename
      end
      scan(names, dir)
    end
  rescue DocumentFile::Error
    []
  end

  private
    # zbarimg exits 4 when an image has no code, so a code on page 1 still counts when page 2 has
    # none. Its XML output keeps line breaks inside a code, which the plain output would not.
    def scan(names, dir)
      output, status = ReceiptScan::ExternalCommand.run("zbarimg", "--quiet", "--xml", "-Sdisable", "-Sqrcode.enable",
                                                        *names, timeout: TIMEOUT, chdir: dir)
      return [] unless [ 0, 4 ].include?(status)

      Nokogiri::XML(output).remove_namespaces!.xpath("//symbol/data").first(MAX_CODES).filter_map do |node|
        data = node["format"] == "base64" ? Base64.decode64(node.text) : node.text
        data.dup.force_encoding(Encoding::UTF_8).scrub.presence
      end
    end
end
