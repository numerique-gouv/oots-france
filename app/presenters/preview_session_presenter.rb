class PreviewSessionPresenter
  # `unavailable`: FranceConnect+ could not be reached.
  def initialize(session, first_request: nil, verdict: nil, unavailable: false, clock: Clock.new)
    @session = session
    @first_request = first_request
    @verdict = verdict
    @unavailable = unavailable
    @clock = clock
  end

  def state
    return :invalid if session.nil?
    return :unavailable if unavailable
    return :refused if refused?
    return :unobtainable if session.unobtainable?

    lifecycle
  end

  delegate :token, :return_location, to: :session

  def segment = session.specification.segment

  # Chapter 4.9 §2, steps 15-17: nothing of the request is shown before the
  # user has identified again.
  def identification_required?
    verdict.nil? && (state == :open || (state.in?(%i[recorded unmatched]) && !session.answered?))
  end

  def names_request? = first_request.present?

  # Chapter 4.9 §2, step 8: who asks, and for what, as the request said it.
  def requester_name = first_request.requester.name

  def evidence_title = first_request.evidence_type.label

  # Nil where the title is in the page's language, or in none the request
  # names (RGAA 8.7 and 8.8).
  def evidence_title_language
    language = first_request.evidence_type.label_language&.downcase.presence
    language unless language.nil? || language == I18n.locale.to_s
  end

  def minutes_left = [((session.decision_deadline - clock.now) / 60).floor, 0].max

  def recorded_decision = (session.decision if state == :recorded)

  # A structured evidence, which the page shows rather than offers: chapter
  # 4.10 §5.1, step 20, « The evidence may need to be transformed to allow the
  # user to preview it ».
  def structured? = names_request? && served_distribution == StudentStatus::DATA

  def student_status = StudentStatus.new(session.document_bytes)

  def offers_document? = names_request? && served_distribution&.format == EvidenceType::PDF

  def document_size = ActiveSupport::NumberHelper.number_to_human_size(session.document_bytes.bytesize)

  # Chapter 4.9 v1.2.3 §2, step 13: a 1.2 visit that brought no safe way back.
  def return_warning? = session.specification.preview_method_slot? && return_location.blank?

  def return_by_form? = session.return_method.in?(%w[POST PUT])

  # A form cannot be redirected to: the page stays only to submit it.
  def leaves_by_redirection? = follows_return? && return_location.present? && !return_by_form?

  # The way back is offered to the browser that made the choice, and to the one
  # whose failed check concluded the address (steps 19-20) — never to another,
  # the way back being someone else's.
  def offers_return?
    case state
    when :recorded, :unmatched, :unobtainable then verdict == :confirmed
    when :refused then verdict == :refused && session.identification_failed?
    else false
    end
  end

  # 2.0 learns the way back from the second request, which may not have come.
  def awaiting_return? = offers_return? && return_location.blank? && !session.specification.preview_method_slot?

  # Taken on its own once known after a choice; after a refusal the user reads
  # first why the evidence cannot be provided (article 16(3) of implementing
  # regulation 2022/1463), and where no document matches them, that none does
  # (chapter 2.1 §3.3).
  def follows_return? = state == :recorded && offers_return?

  private

  def served_distribution = ServedEvidenceType.distribution_for(first_request.evidence_type)

  def lifecycle
    return :expired if session.expired?
    return :open if session.openable?
    return :invalid unless session.decided? || session.answered?

    session.unmatched? ? :unmatched : :recorded
  end

  # Chapter 4.9 §2, steps 19-20: this browser failed the identity check, or
  # someone's failure concluded the address.
  def refused? = verdict.in?(%i[refused rejected]) || session.identification_failed?

  attr_reader :session, :first_request, :verdict, :unavailable, :clock
end
