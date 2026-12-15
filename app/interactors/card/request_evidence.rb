module Card
  # What the request card does the instant the user clicks: call the contract
  # with the beneficiary token the portal sealed for this click, and keep what
  # it needs to say of the exchange afterwards.
  #
  # The click is the explicit request — chapter 4.5.1 §2.3 allows the
  # `IssueDateTime` no material distance from it —, so what was shown travels
  # with it rather than being resolved again: the requirement, the type and
  # the answers the user saw (OOTS-351 RG16).
  #
  # The memory is written only once the contract has accepted (OOTS-351 RG44), and
  # keeps neither the identity nor the evidence (OOTS-351 RG43).
  class RequestEvidence < ApplicationInteractor
    # The three refusals that never open an exchange, told apart by status
    # because that is all a service provider's server has to go on. Anything
    # else is reported with its status rather than folded into one of the three:
    # a `500` is this deployment's own configuration, and calling it a refusal
    # would send the reader looking at the request.
    STATUS_FAILURES = {
      422 => :demo_refused,
      501 => :demo_locked,
      502 => :demo_not_forwarded,
    }.freeze

    def call
      answer = ask_the_contract
      return refuse(answer) unless answer.accepted?

      context.answer = answer
      context.request = keep(answer)
    rescue Faraday::Error, UnusableKeySetError => e
      Rails.logger.warn(LogLine.t('interactors.card.request_evidence.unreachable', error: e.message))

      fail_with_error(:demo_unreachable, errors: [e.message])
    end

    private

    def keep(answer) = Request.create!(exchange_id: answer.exchange_id, **asked, **named_type)

    def ask_the_contract
      client.fetch(procedure_code: context.procedure_code, country_code: context.country_code, token: context.token,
        requirement_id: named['requirement'], evidence_type_id: evidence_type['id'], provider_classifications: answers,
        **demonstration_parameters)
    end

    # The line and the requirement outside its procedure the demonstration's
    # cards ask for, and no other portal's.
    def demonstration_parameters
      { specification: context.specification&.identifier, outside_procedure: context.outside_procedure.present? }
    end

    def named = context.named

    def evidence_type = context.evidence_type

    def answers = context.answers.to_h.fetch(evidence_type['id'], {})

    # What the card showed of the requirement and its combination.
    def asked
      { procedure_code: context.procedure_code, country_code: context.country_code, requirement_id: named['requirement'],
        requirement_name: named['label'], requirement_language: named['language'],
        evidence_type_list_id: named['evidence_type_list'], combination: named, position: context.position,
        provider_classifications: answers }
    end

    # What it showed of the type asked: requirement 27 of chapter 1 §2.
    def named_type
      { evidence_type_id: evidence_type['id'], evidence_type_name: evidence_type['label'],
        evidence_type_language: evidence_type['language'], provider_name: evidence_type['provider'],
        provider_language: evidence_type['provider_language'] }
    end

    def refuse(answer)
      Rails.logger.warn(LogLine.t('interactors.card.request_evidence.refused', status: answer.status, error: answer.error))
      key = STATUS_FAILURES.fetch(answer.status, :demo_unexpected)
      fail_with_error(key, errors: [answer.status.to_s, answer.error].compact_blank)
    end

    def client = context.evidence_request_client ||= Demo::EvidenceRequestClient.new
  end
end
