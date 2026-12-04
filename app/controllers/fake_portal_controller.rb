# A fake procedure portal, for a development machine and the suites only: a
# page of another origin than the deployment's that places the request card,
# its token route, and the address the evidence is delivered to. It is where
# the card is looked at (RG41); `db/seeds.rb` registers its service provider.
#
# Its session is a cookie its page sets, behind which the token route seals
# a fixed identity — the student France itself matches —: without the cookie,
# the route answers `401`, as a real portal's does once its session expired.
class FakePortalController < ApplicationController
  SIRET = '00000000000005'.freeze

  SESSION = :faux_portail_session

  IDENTITY = { given_name: 'Jacques', family_name: 'Martin', birthdate: '2004-01-01', level_of_assurance: 'Substantial',
               gender: 'male', place_of_birth: '75102' }.freeze

  skip_forgery_protection only: %i[token document]

  layout false

  # Opened under the deployment's own host, the page would share the card's
  # origin: it is sent to the loop address, which is another origin for the
  # browser and the same machine.
  def show
    return redirect_to(loop_address, allow_other_host: true) if request.host == 'localhost'

    cookies[SESSION] = { value: '1', httponly: true, same_site: :lax }
    @procedure_code = params[:demarche].to_s.presence_in(ProcedureCode::ADMITTED) || 'T1'
    @language = params[:lang].to_s.presence_in(%w[fr en])
  end

  # The token route of RG6 and RG7: `{}` asks a beneficiary token,
  # `{ "echange": … }` a call token reading that exchange alone.
  def token
    return head(:unauthorized) if cookies[SESSION].blank?

    exchange_id = JSON.parse(request.raw_post.presence || '{}')['echange']
    render json: { jeton: exchange_id ? call_token(exchange_id.to_s) : beneficiary_token }
  rescue JSON::ParserError, NoMethodError
    head :bad_request
  end

  # Where the evidence is delivered: checked as any service provider checks
  # it, and dropped — the fake portal has nothing to do with it.
  def document
    Demo::DeliverySignatureVerifier.new.call(request.headers['Oots-Signature'], body: request.raw_post,
      exchange_id: params[:echange], conversation_id: params[:conversation])
    head :ok
  rescue Demo::DeliverySignatureVerifier::Refused
    head :unauthorized
  end

  private

  # What the portal resumes the card on, which a return or the form gave back.
  # What the form sent, which the page lists.
  helper_method def submitted = request.query_parameters.except('demarche', 'lang')

  helper_method def exchanges = params[:oots_echange].to_s

  def loop_address = request.original_url.sub('//localhost', '//127.0.0.1')

  def beneficiary_token = Demo::BeneficiaryTokenWriter.new.call(Demo::UserIdentity.new(IDENTITY), requester_id: SIRET)

  def call_token(exchange_id) = Demo::CallTokenWriter.new.call(exchange_id, requester_id: SIRET)
end
