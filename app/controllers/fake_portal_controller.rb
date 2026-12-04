# A fake procedure portal, for a development machine and the suites only: a
# page of another origin than the deployment's that places the request card,
# beside its token route (`FakePortal::TokensController`) and the address the
# evidence is delivered to (`FakePortal::DocumentsController`). It is where the
# card is looked at (RG41); `db/seeds.rb` registers its service provider.
class FakePortalController < ApplicationController
  SIRET = '00000000000005'.freeze

  # The portal's session, which its token route requires.
  SESSION = :faux_portail_session

  # The address the loop answers on, another origin than `localhost` for the
  # browser and the same machine.
  LOOP = '127.0.0.1'.freeze

  layout false

  # Opened under `localhost`, the page would share the card's origin: it is
  # sent to the loop address.
  def show
    return redirect_to(fake_portal_url(host: LOOP, port: request.port), allow_other_host: true) if request.host == 'localhost'

    cookies[SESSION] = { value: '1', httponly: true, same_site: :lax }
    @procedure_code = params[:demarche].to_s.presence_in(ProcedureCode::ADMITTED) || 'T1'
    @language = params[:lang].to_s.presence_in(%w[fr en])
  end

  private

  # What the form sent, which the page lists.
  helper_method def submitted = request.query_parameters.except('demarche', 'lang')

  # What the portal resumes the card on, which a return or the form gave back.
  helper_method def exchanges = params[:oots_echange].to_s
end
