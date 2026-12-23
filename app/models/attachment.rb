# `present?` tells it from `EmptyAttachment` — never the class name, which a
# subclass would make wrong.
class Attachment
  MIME_TYPE = EvidenceType::PDF

  attr_reader :identifier, :content, :mime_type

  def initialize(identifier, content, mime_type: MIME_TYPE)
    @identifier = identifier
    @content = content
    @mime_type = mime_type
  end

  def present? = true
end
