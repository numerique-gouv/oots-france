module Card
  # What the request card does when it reads that the correspondent asks for a
  # preview: confirm it under a beneficiary token the portal sealed for it,
  # with the answers its memory keeps (OOTS-351 RG46), and keep the link France answers
  # with — chapter 4.9 §5, « Provide a departure page for the user to navigate
  # to the Preview Space ».
  #
  # The return address is the portal's page, with `oots_echange` naming every
  # exchange the card follows (OOTS-351 RG19): the portal resumes on it.
  #
  # Under the row's lock, as `Demo::ConfirmPreview`, and never twice.
  class ConfirmPreview < ApplicationInteractor
    def call
      request = context.request

      request.with_lock do
        next if request.preview_link?

        answer = confirm(request)
        answer.confirmed? ? keep(request, answer) : unconfirmed(answer.error.presence || answer.status.to_s)
      end
    rescue DemoContractError => e
      unconfirmed(e.message)
    end

    private

    def confirm(request)
      client.confirm(exchange_id: request.exchange_id, token: context.token, resume_location: context.resume_location,
        provider_classifications: request.provider_classifications)
    end

    def keep(request, answer)
      request.update!(
        preview_address: answer.preview_location, preview_method: answer.preview_method,
        preview_body: answer.preview_body,
        preview_descriptions: context.state.preview_descriptions.map do |described|
          { 'language' => described['langue'], 'text' => described['texte'] }
        end,
      )
    end

    def unconfirmed(reason)
      Rails.logger.warn(LogLine.t('interactors.card.confirm_preview.unconfirmed',
        exchange: context.request.exchange_id, error: reason))

      fail_with_error(:demo_preview_unconfirmed, errors: [reason])
    end

    def client = context.confirmation_client ||= Demo::PreviewConfirmationClient.new
  end
end
