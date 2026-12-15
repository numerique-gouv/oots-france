module Card
  # The confirmation of the preview a correspondent asked for, which the frame
  # makes as soon as the zone says one awaits it, under a beneficiary token the
  # portal sealed for it. Answered with the zone, the departure page standing
  # where the confirmation succeeded (OOTS-351 RG17), the failure said where it did not
  # (OOTS-351 RG25).
  class PreviewConfirmationsController < BaseController
    def create
      confirmed = followed_exchanges.find { |each| each.exchange_id == params[:exchange].to_s }
      followed = confirmed&.wording&.awaiting_confirmation? ? followed_after(confirmed) : followed_exchanges

      render_fragment followed_zone(followed)
    end

    private

    # Every exchange read again, the confirmed one with what went wrong, if
    # anything.
    def followed_after(confirmed)
      failure = confirm(confirmed)
      call_tokens.map { |id, token| follow(id, token, unconfirmed: (failure if id == confirmed.exchange_id)) }
    end

    # No token from the portal, or nothing kept of the answers the request was
    # sent on, which the confirmation owes the contract (OOTS-351 RG46).
    def confirm(confirmed)
      token = params[:token].presence
      return unconfirmable(confirmed) if token.nil? || confirmed.request.nil?

      result = Card::ConfirmPreview.call(request: confirmed.request, token:, resume_location:,
        state: confirmed.answer)
      result.error unless result.success?
    end

    def unconfirmable(confirmed)
      Rails.logger.warn(LogLine.t('controllers.card.preview_confirmations.unconfirmed',
        exchange: confirmed.exchange_id, token: params[:token].present?, memory: confirmed.request.present?))
      I18n.t('controllers.card.preview_confirmations.unconfirmable')
    end

    # The portal's page, with the exchanges the card follows (OOTS-351 RG19).
    def resume_location
      address = URI.parse(carried.page)
      kept = URI.decode_www_form(address.query.to_s).reject { |(name, _)| name == 'oots_exchange' }
      address.query = URI.encode_www_form([*kept, ['oots_exchange', call_tokens.keys.join(' ')]])
      address.fragment = nil
      address.to_s
    end
  end
end
