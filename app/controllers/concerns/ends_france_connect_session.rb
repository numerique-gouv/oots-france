# `::Demo::` and not `Demo::`: the controllers including this live in `Admin`, where `Demo` names
# the controllers of the demonstration.
module EndsFranceConnectSession
  private

  def end_of_france_connect_session(identity)
    return nil if identity.nil?

    instance = Settings.france_connect_instance(identity.france_connect)
    return undeclared_france_connect(identity) if instance.nil?

    result = ::Demo::EndIdentification.call(identity:, instance:)
    return nil unless result.success?

    session[:france_connect_logout] = result.state

    result.end_session_url
  end

  def undeclared_france_connect(identity)
    Rails.logger.warn(LogLine.t('controllers.ends_france_connect_session.undeclared', name: identity.france_connect))

    nil
  end
end
