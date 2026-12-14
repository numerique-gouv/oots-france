module Demo
  # The two entrances of the demonstration procedure, registered as any French
  # service provider is: the procedure is a client of the requester contract,
  # and not a favoured path (`docs/oots_context.md`), so its registrations pass
  # the checks of every other one.
  #
  # Under every procedure a request admits, none exempted from the preview, no
  # agent named. Their origin is the deployment's own, where the procedure's
  # pages are served. Their addresses are under it where it is served in HTTPS;
  # without TLS — the local stack and continuous integration —, under the
  # service of the stack, the evidence being delivered by the worker, in a
  # container where `localhost` is the worker.
  #
  # `register!` writes them or puts them back, and is played again at every
  # setup and update of a deployment.
  module Registrations
    PATH = '/demo'.freeze
    KEYS_PATH = "#{PATH}/auth/cles_publiques".freeze
    DELIVERY_PATH = "#{PATH}/oots/document".freeze

    module_function

    def register!
      RequesterRegistration.transaction { Entrance::ALL.map { |entrance| register(entrance) } }
    end

    def register(entrance)
      registration = RequesterRegistration.find_or_initialize_by(siret: entrance.requester_id)
      registration.assign_attributes(name: entrance.requester_name, jwks_url: "#{address}#{KEYS_PATH}",
        delivery_url: "#{address}#{DELIVERY_PATH}", origins: [origin], agent_emails: [])
      registration.replace_procedures!(ProcedureCode::ADMITTED.index_with(nil))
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
