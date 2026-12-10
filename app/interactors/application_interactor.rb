# One step of an exchange.
#
# `fail_with_error` follows the convention of the team's other applications: a
# failure is structured, never a bare string. The key carries the EDM code when
# there is one, because these failures are not flow control — they become
# `rs:Exception` elements in a response, or an HTTP status handed back to the
# French service provider.
class ApplicationInteractor
  include Interactor

  # The infrastructure a step gives itself when its caller names none, in the
  # form the builders already use for `Clock` and `UuidGenerator`: a caller
  # passes only what varies, and a spec still overrides by keyword.
  #
  # Here rather than in each step, because these three are wanted by most of
  # them — the trail by seven — and one line repeated is one line to find again
  # the day a class is renamed. What only two steps want they name themselves,
  # where the reader of those steps will look for it.
  #
  # `||=` on the context, never a memo of the instance: an organizer shares one
  # context across its chain, and that sharing is what keeps a single
  # `UuidGenerator` minting every identifier of one exchange.

  # The failures this application knows how to say. A `fail_with_error` on a key
  # absent from here has no wording, and the console would render an empty
  # alert title.
  FAILURES = %i[agent_refused common_services_refused declaration_incomplete demo_delivery_keys_unreachable demo_delivery_unauthenticated demo_evidence_empty demo_evidence_untyped demo_locked demo_not_forwarded demo_refused demo_unexpected
                demo_preview_unconfirmed demo_unplaceable demo_unreachable evidence_erased evidence_not_arrived evidence_not_held evidence_type_services evidence_type_unchosen evidence_type_unpublished
                exemption_not_declared format_not_published french_parties modelled_format_withdrawn
                gateway_refused identification_refused invalid_configuration
                invalid_directory_entry invalid_token lcm_submission_expired lcm_submission_interrupted lcm_submission_waiting no_evidence_type no_provider preview_not_awaited procedure_not_registered requester_keys_unreachable
                requirement_no_match provider_classification_required sign_in_failed unknown_country
                unknown_evidence_type unknown_procedure unknown_requester unknown_requirement unannounced_specification
                unsupported_specification].freeze

  # A reading of a received message that may itself be unreadable, where that
  # second failure is an answer and not an incident: what cannot be read is
  # recorded as absent. `IncomingMessage::Process` correlates past a body that
  # names no request, `OpenExchange` opens a row past a requester it cannot
  # read, and `EvidenceProvision::RejectUnanswerableRequester` and
  # `RejectUnidentifiedRequest` write the journal line of a refusal, the first
  # past the very failure it is refusing —
  # `RetrievedMessageParser#body` memoises only a success, so a body broken
  # enough to raise raises again at every call, and taking that second raise
  # would lose the line that says why nothing was answered.
  #
  # Here rather than in each of them, for the reason the defaults above are
  # here: one line repeated is one line to find again the day it must change.
  def readable
    yield
  rescue UnreadableMessageError
    nil
  end

  # Named details ride along with the failure, so that a caller reading it —
  # a controller, a presenter — asks what happened rather than re-reading the
  # French sentence composed from it. The key and the descriptions are what
  # every failure carries; the rest is what one failure knows and the others
  # do not.
  def fail_with_error(key, errors: [], **details)
    context.fail!(error: { key:, errors:, **details })
  end

  # A refusal pronounced before anything is submitted: the exchange carries the
  # reason, and the caller gets it back as a structured failure.
  #
  # No EDM code, ever: the eight exceptions of chapter 4.5.3 are all generated
  # by a server handling a client's request, and none names a sender whose own
  # submission never left. The description is then the only thing that says to
  # whom the failure belongs.
  #
  # Named neither `abandon` nor `abandon_exchange`: `AbandonsExchange`
  # already carries the second, and means something else by it — it settles an
  # exchange no caller is waiting on, and leaves it to whoever rescued the
  # failure whether the interactor fails too.
  def fail_exchange(exchange, key, description)
    exchange.failed!(code: nil, description:)
    fail_with_error(key, errors: [description])
  end

  private

  def gateway = context.gateway ||= DomibusClient.new

  def uuid = context.uuid ||= UuidGenerator.new

  def clock = context.clock ||= Clock.new

  def audit_trail = context.audit_trail ||= AuditTrail.new
end
