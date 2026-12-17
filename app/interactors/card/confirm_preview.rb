module Card
  # What the request card does when it reads that the correspondent asks for a
  # preview: confirm it under a beneficiary token the portal sealed for it,
  # with the answers its memory keeps (OOTS-351 RG46), and keep the link France answers
  # with — chapter 4.9 §5, « Provide a departure page for the user to navigate
  # to the Preview Space ».
  #
  # The return address is the portal's page, with `oots_exchange` naming every
  # exchange the card follows (OOTS-351 RG19): the portal resumes on it.
  #
  # Under the row's lock, and never twice. A refusal or an unreachable contract
  # comes out of the lock as a reason, not as an exception: the contract, called
  # in the process, writes the exchange log on the same connection, and an
  # exception crossing the lock would roll that back.
  class ConfirmPreview < ApplicationInteractor
    def call
      request = context.request
      failure = request.with_lock { confirm_once(request) }
      unconfirmed(failure) if failure
    end

    private

    # The reason it was not confirmed, or nothing.
    def confirm_once(request)
      return if request.preview_link?

      answer = confirm(request)
      return answer.error.presence || answer.status.to_s unless answer.confirmed?

      keep(request, answer)
      nil
    rescue DemoContractError => e
      e.message
    end

    def confirm(request)
      contract.confirm_preview(exchange_id: request.exchange_id, token: context.token, resume_location: context.resume_location,
        provider_classifications: request.provider_classifications)
    end

    def keep(request, answer)
      request.update!(
        preview_address: answer.preview_location, preview_method: answer.preview_method,
        preview_body: answer.preview_body,
        preview_descriptions: context.state.preview_descriptions.map do |described|
          { 'language' => described['language'], 'text' => described['text'] }
        end,
      )
    end

    def unconfirmed(reason)
      Rails.logger.warn(LogLine.t('interactors.card.confirm_preview.unconfirmed',
        exchange: context.request.exchange_id, error: reason))

      fail_with_error(:demo_preview_unconfirmed, errors: [reason])
    end

    def contract = context.requester_contract ||= RequesterContract.new
  end
end
