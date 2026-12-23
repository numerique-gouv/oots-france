# No TDD chapter governs the content of an `application/pdf`: chapter 4.7 §5
# fixes its media type and its size, chapter 4.5.1 §3.5 makes the PDF the
# human-readable form, and neither says what goes on the page.
class EvidenceDocumentBuilder
  # A TrueType font, and never one of the AFM fonts prawn ships — the only ones
  # it ships, Helvetica, Times, Courier, Symbol and ZapfDingbats. Those encode
  # Windows-1252 and *raise* `Prawn::Errors::IncompatibleStringEncoding` on
  # anything outside it, so a Greek or a Polish title — which chapter 4.5.1 §3.5
  # lets a request carry, and which this document must print in the language it
  # was given in — would fail the construction of the whole response. A TrueType
  # font draws a glyph it lacks as `.notdef` and raises nothing.
  #
  # Versioned here rather than taken from the system, which a container need not
  # carry.
  FONT_PATH = 'assets/DejaVuSans.ttf'.freeze
  FONT_NAME = 'DejaVu Sans'.freeze

  FLAG_PATH = 'assets/drapeau.png'.freeze
  FLAG_WIDTH = 78

  MARINE = '000091'.freeze
  GREY = '666666'.freeze

  # The response carries more of a subject than these fields — `R-EDM-RESP-S041`
  # admits the eIDAS identifier and the place of birth, `-S042` the eIDAS
  # identifier beside the name — and none of that is printed here.
  SUBJECT_FIELDS = {
    NaturalPerson => %i[family_name given_name date_of_birth].freeze,
    LegalPerson => %i[legal_name].freeze,
  }.freeze

  def initialize(evidence_id:, instant:, evidence_type:, beneficiary:)
    @evidence_id = evidence_id
    @instant = instant
    @evidence_type = evidence_type
    @beneficiary = beneficiary
  end

  # `CreationDate` is the instant received and never `Time.now`, which is what
  # prawn would otherwise stamp: two builds of one response would hash
  # differently.
  #
  # Written in UTC because prawn stamps the offset of the object it is handed:
  # one moment given as a Paris `Time` and as a UTC one would otherwise produce
  # two different documents, and what the journal reads back from its own column
  # is a UTC one. `getutc` and not `utc`, which converts its receiver in place —
  # an instant this class does not own, and which raises `FrozenError` when it is
  # frozen, as a clock stopped for a test legitimately is.
  def render
    pdf = Prawn::Document.new(info: { CreationDate: instant.getutc })
    pdf.font_families.update(FONT_NAME => { normal: Rails.root.join(FONT_PATH).to_s })
    pdf.font(FONT_NAME)

    draw(pdf)
    pdf.render
  end

  private

  # Private: the subject carries more than this document may show of it, and a
  # reader handing it back whole would undo what `SUBJECT_FIELDS` holds.
  attr_reader :evidence_id, :instant, :evidence_type, :beneficiary

  def draw(pdf)
    draw_heading(pdf)
    draw_section(pdf, I18n.t('builders.evidence_document_builder.sections.evidence_type'), evidence_type_lines)
    draw_section(pdf, I18n.t('builders.evidence_document_builder.sections.subject'), subject_lines)
    draw_identifier(pdf)
  end

  def draw_heading(pdf)
    pdf.image Rails.root.join(FLAG_PATH).to_s, width: FLAG_WIDTH
    pdf.move_down 18
    write(pdf, I18n.t('builders.evidence_document_builder.title'), size: 20, color: MARINE)
    pdf.move_down 6
    write(pdf, issued_at, size: 10, color: GREY)
  end

  def draw_section(pdf, heading, lines)
    pdf.move_down 24
    write(pdf, heading, size: 13, color: MARINE)
    pdf.move_down 4
    pdf.stroke_color GREY
    pdf.stroke_horizontal_rule
    pdf.move_down 10
    lines.each { |line| write(pdf, line, size: 11) }
  end

  def draw_identifier(pdf)
    pdf.move_down 24
    write(pdf, I18n.t('builders.evidence_document_builder.identifier', id: evidence_id), size: 10, color: GREY)
  end

  # `inline_format` is left off — its default — and must stay off: the titles
  # and the names below come from a foreign correspondent, and prawn would read
  # a `<b>` of theirs as markup of ours.
  def write(pdf, text, size:, color: '000000')
    pdf.text(text, size:, color:, leading: 3)
  end

  def issued_at
    paris = instant.in_time_zone

    I18n.t('builders.evidence_document_builder.issued_at',
      date: paris.strftime(I18n.t('builders.evidence_document_builder.date_format')),
      time: paris.strftime(I18n.t('builders.evidence_document_builder.time_format')))
  end

  def evidence_type_lines
    [I18n.t('builders.evidence_document_builder.classification', value: evidence_type.id)] +
      evidence_type.descriptions.map do |language, title|
        I18n.t('builders.evidence_document_builder.type_title', language:, value: title)
      end
  end

  # `fetch` rather than a default: a subject of a type nobody listed must fail
  # the construction rather than produce a document silently saying nothing of
  # whom it is about.
  def subject_lines
    fields = SUBJECT_FIELDS.fetch(beneficiary.class) do
      raise ConfigurationError,
        I18n.t('builders.evidence_document_builder.unknown_subject', type: beneficiary.class)
    end

    fields.map do |field|
      I18n.t("builders.evidence_document_builder.fields.#{field}", value: beneficiary.public_send(field))
    end
  end
end
