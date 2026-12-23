class ErrorResponseParser
  include SlotReading
  include ErrorEnvelopeConformance
  include ErrorExceptionConformance
  include ErrorAgentConformance
  include ErrorRegRepShapeConformance
  include ErrorWordingConformance

  # Six rules of chapter 4.6 take a different shape on each line, and four exist
  # on the earlier one alone.
  attr_reader :specification

  # Nothing raises here: `IncomingMessage::Process` journals an arrival before it
  # dispatches it, so a refusal in this constructor would leave the line of an
  # unreadable report carrying no rule.
  def initialize(document, specification: EdmSpecification.preferred)
    @document = document
    @specification = specification
  end

  # The rules of chapter 4.6 judged on the report, all `FATAL` and none of them
  # refused: the chapter assigns the duty of validating to nobody, and chapter
  # 4.5.3 opens no error path from a portal back to a provider.
  #
  # `expected` is the version the exchange runs on, which `R-EDM-ERR-C001` is
  # judged against: a report is held to the line its own request was written in,
  # which makes a correspondent's drift visible. A report no exchange could be
  # correlated to is judged in its own version.
  def violations(expected: nil)
    [
      *envelope_violations(expected || specification),
      *exception_violations,
      *agent_violations,
      *shape_violations,
      *wording_violations,
    ].compact
  end

  def request_id = attribute(response, 'requestId')

  def provider_country
    agent = slot_content('ErrorProvider', response, './sdg:Agent')

    agent_country(agent) if agent
  end

  # R-EDM-ERR-C026 requires the attribute; nothing guarantees the
  # correspondent obeys, so its absence must not raise.
  def code = attribute(exception, 'code')

  def message = attribute(exception, 'message')

  def severity = attribute(exception, 'severity')

  # Read from the severity, which R-EDM-ERR-C022 ties to the preview slot, and
  # not from the exception type, whose prefix is bound in the document and
  # cannot be compared as a string.
  def preview_required? = severity == EdmException::PREVIEW_REQUIRED

  # The slot as it arrived, unvetted: chapter 4.8 has the requester log the
  # preview location of an error response, and an address we refused to follow
  # is exactly the one a dispute will be about.
  #
  # Optional: `R-EDM-ERR-C022` puts the slot on one severity only.
  def declared_preview_location = optional_slot_text('PreviewLocation', exception)

  # A foreign correspondent chooses this address and a browser follows it on our
  # own origin: Rails escapes the HTML but does not vet the scheme, and
  # `javascript:…` would be executable there.
  def preview_location
    location = declared_preview_location

    location if usable?(location)
  end

  def preview_location? = preview_location.present?

  # Chapter 4.9 §5, « Process the language specific information of the preview
  # location description metadata »: one entry per `rim:LocalizedString`, in the
  # order received.
  def preview_descriptions
    path = "./rim:Slot[@name='PreviewDescription']/rim:SlotValue/rim:Value/rim:LocalizedString"

    all(exception, path).map do |localised|
      { 'language' => attribute(localised, 'lang', 'xml'), 'text' => attribute(localised, 'value') }
    end
  end

  # Nil where the slot is absent or holds none of the three `R-EDM-ERR-C021`
  # admits: `PreviewLink` then reaches the space the way a link is followed.
  def preview_method
    declared = optional_slot_text('PreviewMethod', exception)&.strip

    declared if ErrorExceptionConformance::PREVIEW_METHODS.include?(declared)
  end

  # The code distinguishes the eight errors of the TDD, which the message
  # alone conflates.
  def description = [code, message].compact_blank.join(' : ')

  private

  attr_reader :document

  # Every context of chapter 4.6 but the four that walk the document opens under
  # the `query:QueryResponse`: a document whose root is something else opens none
  # of them, and `R-EDM-ERR-S001` is the rule that says so.
  def declared_response = at(document, RESPONSE)

  def response
    @response ||= declared_response ||
                  raise(UnreadableMessageError, I18n.t('parsers.not_a_query_response'))
  end

  def exception
    @exception ||= at(response, './rs:Exception') ||
                   raise(UnreadableMessageError, I18n.t('parsers.error_response.no_exception'))
  end

  # In the scheme chapter 4.9 §4 requires, or in `http://` where this deployment
  # itself runs without TLS.
  def usable?(location)
    address = WebAddress.new(location)

    address.openable? && address.admitted?
  end

  def violation(rule, key, **)
    BusinessRuleViolation.new(rule:, description: I18n.t("parsers.error_response.#{key}", **))
  end

  def named(declared, key) = declared.presence || I18n.t("parsers.error_response.#{key}")
end
