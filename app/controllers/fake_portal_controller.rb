# A fake procedure portal, for a development machine and the suites only: a
# page of another origin than the deployment's that places the request card,
# beside its token route (`FakePortal::TokensController`) and the address the
# evidence is delivered to (`FakePortal::DocumentsController`). It is where the
# card is looked at (OOTS-351 RG41); `db/seeds.rb` registers its service provider.
class FakePortalController < ApplicationController
  SIRET = '00000000000005'.freeze

  # The portal's session, which its token route requires.
  SESSION = :faux_portail_session

  # The address the loop answers on, another origin than `localhost` for the
  # browser and the same machine.
  LOOP = '127.0.0.1'.freeze

  # What the page reads of its address, which the move to the loop address
  # keeps.
  CARRIED = %w[demarche lang attente oots_echange].freeze

  layout false

  # What a portal's own policy admits for the card: the loader and its
  # stylesheet, and the frame, all from OOTS-France.
  content_security_policy do |policy|
    policy.script_src :self, Settings.oots_france_url
    policy.style_src :self, Settings.oots_france_url
    policy.frame_src Settings.oots_france_url
  end

  # Opened under `localhost`, the page would share the card's origin: it is
  # sent to the loop address.
  def show
    return redirect_to(loop_address, allow_other_host: true) if request.host == 'localhost'

    cookies[SESSION] = { value: '1', httponly: true, same_site: :lax }
    @procedure_code = params[:demarche].to_s.presence_in(ProcedureCode::ADMITTED) || 'T1'
    @language = params[:lang].to_s.presence_in(%w[fr en])
  end

  private

  def loop_address
    fake_portal_url(**request.query_parameters.slice(*CARRIED).symbolize_keys, host: LOOP, port: request.port)
  end

  # What the form sent, which the page lists.
  helper_method def submitted = request.query_parameters.except('demarche', 'lang', 'attente')

  # How long the page holds the loader back, for the placeholder to be looked
  # at: `?attente=<secondes>`, at most a minute.
  helper_method def waiting = params[:attente].to_s[/\A\d+\z/]&.to_i&.clamp(1, 60)

  # What the portal resumes the card on, which a return or the form gave back.
  helper_method def exchanges = params[:oots_echange].to_s
end
