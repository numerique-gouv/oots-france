module Card
  # The click is the explicit request — chapter 4.5.1 §2.3 allows the
  # `IssueDateTime` no material distance from it —, so what was shown travels
  # with it rather than being resolved again: the requirement, the type and the
  # answers the user saw (OOTS-351 RG16).
  #
  # The memory keeps neither the identity nor the evidence (OOTS-351 RG43).
  class RequestEvidence < ApplicationInteractor
    # Any other status is reported as it is rather than folded into one of these
    # three: a `500` is this deployment's own configuration, and calling it a
    # refusal would send the reader looking at the request.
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
    rescue DemoContractError => e
      Rails.logger.warn(LogLine.t('interactors.card.request_evidence.unreachable', error: e.message))

      fail_with_error(:demo_unreachable, errors: [e.message])
    end

    private

    def keep(answer) = Request.create!(exchange_id: answer.exchange_id, **asked, **named_type)

    def ask_the_contract
      contract.request_evidence(procedure_code: context.procedure_code, country_code: context.country_code, token: context.token,
        requirement_id: named['requirement'], evidence_type_id: evidence_type['id'], provider_classifications: answers,
        **demonstration_parameters)
    end

    def demonstration_parameters
      { specification: context.specification, outside_procedure: context.outside_procedure.present? }
    end

    def named = context.named

    def evidence_type = context.evidence_type

    def answers = context.answers.to_h.fetch(evidence_type['id'], {})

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

    def contract = context.requester_contract ||= RequesterContract.new
  end
end
