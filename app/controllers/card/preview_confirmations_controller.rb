module Card
  class PreviewConfirmationsController < BaseController
    def create
      confirmed = followed_exchanges.find { |each| each.exchange_id == params[:exchange].to_s }
      followed = confirmed&.wording&.awaiting_confirmation? ? followed_after(confirmed) : followed_exchanges

      render_fragment followed_zone(followed)
    end

    private

    def followed_after(confirmed)
      failure = confirm(confirmed)
      call_tokens.map { |id, token| follow(id, token, unconfirmed: (failure if id == confirmed.exchange_id)) }
    end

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

    def resume_location
      address = URI.parse(carried.page)
      kept = URI.decode_www_form(address.query.to_s).reject { |(name, _)| name == 'oots_exchange' }
      address.query = URI.encode_www_form([*kept, ['oots_exchange', call_tokens.keys.join(' ')]])
      address.fragment = nil
      address.to_s
    end
  end
end
