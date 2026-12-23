class FranceConnectController < ApplicationController
  include ChosenLanguage
  include DemoIdentityCookie
  include RecognisesAdministrator
  include RefusesIdentification
  include TiesReturnToDeparture

  # The « Client keys url » of the demonstration procedure.
  def public_keys = render(json: PublicKeySet.new(Settings.france_connect_private_key_jwk).to_h)

  # Redirects rather than renders, whichever way it goes: an authorization code is single use, and
  # leaving in the history a page that carries one invites replaying it.
  #
  # The line, the procedure and the entrance come from the departure: these addresses are
  # declared to FranceConnect+ once and for all, and name none of the three.
  def login_callback
    expected = held_departure
    specification, procedure, entrance = departed_walk(expected)
    result = completed_identification(expected)

    return refuse_identification(result, version: specification&.segment, procedure:, entrance:) unless result.success?
    return refuse_incomplete_departure(entrance) unless entrance.example? || (specification && procedure)

    enter_walk(result.identity, specification, procedure, entrance)
  end

  # A page, where the other return is a redirection: after the console's sign-out FranceConnect+
  # brings back here a user with no session left, and there is nothing to send them on to.
  def logout_callback
    expected = session.delete(:france_connect_logout)
    home = session.delete(:france_connect_logout_home)

    @acknowledged = expected.present? && params[:state] == expected
    @back = back_from_sign_out
    return unless @acknowledged && home

    redirect_to home, notice: :'controllers.france_connect.signed_out'
  end

  private

  def refuse_incomplete_departure(entrance)
    Rails.logger.warn(LogLine.t('controllers.france_connect.incomplete_departure'))
    reason = t('controllers.france_connect.incomplete_departure')

    redirect_to demo_path(:root, entrance:), flash: { alert: :'interactors.failures.identification_refused', details: [reason] }
  end

  def held_departure
    departure = session[:france_connect]
    session.delete(:france_connect) if tied_to?(departure)
    departure
  end

  def departed_walk(expected)
    departure = expected.to_h.symbolize_keys
    entrance = expected ? Demo::Entrance.named(departure[:entrance]) : unattributed_entrance

    [EdmSpecification.from_segment(departure[:version]), departure[:procedure].presence_in(ProcedureCode::ADMITTED),
     entrance]
  end

  def unattributed_entrance
    if Demo::Entrance::PUBLIC.open? && !administrator_signed_in?
      Demo::Entrance::PUBLIC
    else
      Demo::Entrance::CONSOLE
    end
  end

  def back_from_sign_out
    return admin_demo_root_path if administrator_signed_in?

    Demo::Entrance::PUBLIC.open? ? demonstration_root_path : root_path
  end

  def enter_walk(identity, specification, procedure, entrance)
    return open_example(identity, entrance) if entrance.example?

    open_journey(identity, specification, procedure, entrance)
    redirect_to demo_path(:documents, entrance:, version: specification.segment, procedure:)
  end

  def open_example(identity, entrance)
    open_journey(identity, EdmSpecification.preferred, entrance.procedure_codes.sole, entrance)

    redirect_to demo_path(:application, entrance:)
  end

  def open_journey(identity, specification, procedure_code, entrance)
    previous = Demo::Journey.from_session(session[entrance.journey_key])
    Demo::Card.forget(previous.id) if previous

    session[entrance.journey_key] = Demo::Journey.opened(specification:, procedure_code:).to_session
    keep_demo_identity(identity, entrance)
  end

  def completed_identification(expected)
    Demo::CompleteIdentification.call(
      code: params[:code], state: params[:state], expected:,
      announced_error: params[:error], error_description: params[:error_description],
    )
  end
end
