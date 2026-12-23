module Demo
  # Without TLS — the local stack and continuous integration —, `address` is
  # the service of the stack, the evidence being delivered by the worker, in a
  # container where `localhost` is the worker.
  module Registrations
    module_function

    def register!(jwks_url:, delivery_url:)
      RequesterRegistration.transaction do
        Entrance::ALL.map { |entrance| register(entrance, jwks_url:, delivery_url:) }
      end
    end

    def register(entrance, jwks_url:, delivery_url:)
      registration = RequesterRegistration.find_or_initialize_by(siret: entrance.requester_id)
      registration.assign_attributes(name: entrance.requester_name, jwks_url:, delivery_url:, origins: [origin],
        agent_emails: [])
      registration.replace_procedures!(entrance.procedure_codes.index_with(nil))
      registration
    end

    def origin
      uri = URI(Settings.oots_france_url)
      "#{uri.scheme}://#{uri.host}#{":#{uri.port}" unless uri.port == uri.default_port}"
    end

    def address
      return origin unless Settings.without_tls?

      "http://#{Settings::GATEWAY_NOTIFICATION_HOST}:#{URI(Settings.oots_france_url).port}"
    end
  end
end
