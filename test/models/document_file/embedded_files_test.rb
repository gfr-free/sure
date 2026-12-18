require "test_helper"

class DocumentFile::EmbeddedFilesTest < ActiveSupport::TestCase
  include ReceiptPdfHelper

  test "lists compressed and uncompressed embedded files and reads them on demand" do
    compressed = receipt_pdf([ "Invoice" ], attachments: { "factur-x.xml" => "<a>compressed</a>" })
    plain = receipt_pdf([ "Invoice" ], attachments: { "notes.xml" => "<a>plain</a>" }, compress: false)

    assert_equal({ "factur-x.xml" => "<a>compressed</a>" }, read_all(compressed))
    assert_equal({ "notes.xml" => "<a>plain</a>" }, read_all(plain))
  end

  test "stops inflating a file at the size limit" do
    bomb = receipt_pdf([ "Invoice" ], attachments: { "factur-x.xml" => "<a>#{'x' * 200_000}</a>", "small.xml" => "<b/>" })

    assert_equal({ "factur-x.xml" => nil, "small.xml" => "<b/>" }, read_all(bomb, max_size: 10.kilobytes))
  end

  test "walks a name tree that repeats its own nodes only once per node" do
    looping = receipt_pdf([ "Invoice" ], extra_objects: [ "<< /Kids [#{([ '6 0 R' ] * 50).join(' ')}] >>" ],
                                       catalog_extra: " /Names << /EmbeddedFiles 6 0 R >>")

    assert_equal [], Timeout.timeout(5) { DocumentFile::EmbeddedFiles.list(looping) }
  end

  test "lists nothing for a PDF without embedded files or one it cannot read" do
    assert_equal [], DocumentFile::EmbeddedFiles.list(receipt_pdf([ "Total 1.00" ]))
    assert_equal [], DocumentFile::EmbeddedFiles.list("%PDF-1.4 broken")
  end

  test "finds the invoice among many other attachments" do
    others = (1..25).to_h { |n| [ format("Anlage_%02d.pdf", n), "%PDF other" ] }
    pdf = receipt_pdf([ "Invoice" ], attachments: others.merge("factur-x.xml" => "<a>invoice</a>"))

    assert_equal "<a>invoice</a>", read_all(pdf)["factur-x.xml"]
  end

  test "skips a broken file entry and keeps the others" do
    pdf = receipt_pdf([ "Invoice" ], extra_objects: [
      "<< /Type /EmbeddedFile /Length 14 >>\nstream\n<a>invoice</a>\nendstream",
      "<< /Type /Filespec /F (factur-x.xml) /EF << /F 6 0 R >> >>",
      "<< /Type /Filespec /F (broken.xml) /EF 4 0 R >>"   # a stream where a dictionary belongs
    ], catalog_extra: " /AF [8 0 R 7 0 R]")

    assert_equal "<a>invoice</a>", read_all(pdf)["factur-x.xml"]
  end

  test "reads a stream whose decode parameters change nothing" do
    data = Zlib::Deflate.deflate("<a>invoice</a>")
    stream_object = DocumentFile::EmbeddedFiles::EmbeddedFile.new(name: "factur-x.xml", stream: PDF::Reader::Stream.new({ Filter: [ :FlateDecode ], DecodeParms: [ nil ] }, data))

    assert_equal "<a>invoice</a>", stream_object.read(max_size: 1.kilobyte)
    predicted = PDF::Reader::Stream.new({ Filter: :FlateDecode, DecodeParms: { Predictor: 12 } }, data)
    assert_nil DocumentFile::EmbeddedFiles.stream_content(predicted, 1.kilobyte)
  end

  private
    def read_all(pdf, max_size: 1.kilobyte)
      DocumentFile::EmbeddedFiles.list(pdf).to_h { |file| [ file.name, file.read(max_size: max_size) ] }
    end
end
