class FakePortalController < ApplicationController
  SIRET = '00000000000005'.freeze

  SESSION = :fake_portal_session

  # Another origin than `localhost` for the browser, on the same machine.
  LOOP = '127.0.0.1'.freeze

  CARRIED = %w[procedure lang country oots_exchange].freeze

  layout false

  content_security_policy do |policy|
    policy.script_src :self, Settings.oots_france_url
    policy.style_src :self, Settings.oots_france_url
    policy.frame_src Settings.oots_france_url
  end

  # Opened under `localhost`, the page would share the card's origin.
  def show
    return redirect_to(loop_address, allow_other_host: true) if request.host == 'localhost'

    cookies[SESSION] = { value: '1', httponly: true, same_site: :lax }
    @procedure_code = params[:procedure].to_s.presence_in(ProcedureCode::ADMITTED) || 'T1'
    @language = params[:lang].to_s.presence_in(%w[fr en])
  end

  private

  def loop_address
    fake_portal_url(**request.query_parameters.slice(*CARRIED).symbolize_keys, host: LOOP, port: request.port)
  end

  helper_method def submitted = request.query_parameters.except('procedure', 'lang', 'country')

  helper_method def default_country = params[:country].to_s.presence

  helper_method def exchanges = params[:oots_exchange].to_s
end
