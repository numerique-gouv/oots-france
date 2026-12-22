module Demo
  # One of the ways a visitor plays the user of a French procedure: the two
  # entrances of the demonstration procedure — the console's, under
  # `/admin/demo`, open to every admitted agent, and the public site's, under
  # `/demonstration`, open to anyone, the same screens under both — and the two
  # example procedures, each a portal of its own: `/demonstration/diplome-etranger`
  # and the simulated Belgian portal of `/demonstration/diplome-francais`.
  # What differs is here — where each keeps its journey and its identity, so
  # that one browser walking several keeps them apart, the requester each asks
  # under, the procedures its registration admits, and the prefix of its named
  # routes. All offer every FranceConnect+ the deployment declares.
  #
  # Read by more than the walk's own controllers: the return from
  # FranceConnect+ serves every entrance, and must read an entrance that is not the
  # address it answers on.
  #
  # `requester_id` is the SIRET the requests of an entrance go out under, and
  # its tokens name in `iss`, and `requester_name` the name the request carries
  # to the correspondent — `Demo::Registrations` registers both —, fictitious
  # ones, so that the journal tells a visitor's requests from an
  # agent's by the requester alone. `procedure_codes` are those the
  # registration admits: every one for the demonstration procedure, which plays
  # any of them, and `AM1` alone for an example procedure, as a real portal
  # registers the procedure it serves. Distinct from
  # `FRENCH_PROVIDER_ID`: the procedure plays C1 where that one
  # plays C4, two roles the TDD separate.
  class Entrance < Data.define(:name, :journey_key, :identity_cookie, :id_token_cookie, :route_prefix, :requester_id,
    :requester_name, :procedure_codes)
    CONSOLE = new(name: 'console', journey_key: :demo_journey, identity_cookie: :demo_identity,
      id_token_cookie: :demo_id_token, route_prefix: 'admin_demo', requester_id: '00000000000003',
      requester_name: 'Université de démonstration', procedure_codes: ProcedureCode::ADMITTED)
    PUBLIC = new(name: 'public', journey_key: :public_demo_journey, identity_cookie: :public_demo_identity,
      id_token_cookie: :public_demo_id_token, route_prefix: 'demonstration', requester_id: '00000000000004',
      requester_name: "Démonstration publique d'OOTS-France", procedure_codes: ProcedureCode::ADMITTED)
    EXAMPLE = new(name: 'example', journey_key: :example_demo_journey, identity_cookie: :example_demo_identity,
      id_token_cookie: :example_demo_id_token, route_prefix: 'demonstration_example', requester_id: '00000000000008',
      requester_name: 'DREETS de démonstration (OOTS-France)', procedure_codes: %w[AM1].freeze)
    # Said Belgian, and asking under the country of France all the same: the
    # query of the requirements names the requester's country (TDD 3.2.4 §4.2).
    BELGIAN_EXAMPLE = new(name: 'belgian_example', journey_key: :belgian_example_demo_journey,
      identity_cookie: :belgian_example_demo_identity, id_token_cookie: :belgian_example_demo_id_token,
      route_prefix: 'demonstration_belgian_example', requester_id: '00000000000010',
      requester_name: 'Administration belge de démonstration (OOTS-France)', procedure_codes: %w[AM1].freeze)
    EXAMPLES = [EXAMPLE, BELGIAN_EXAMPLE].freeze
    ALL = [CONSOLE, PUBLIC, *EXAMPLES].freeze

    # The console wherever a departure kept no entrance it could be told by.
    def self.named(name) = ALL.find { |entrance| entrance.name == name.to_s } || CONSOLE

    # Whether `id` is the SIRET one of the entrances asks under, which only
    # `rails demo:register` registers.
    def self.requester?(id) = ALL.any? { |entrance| entrance.requester_id == id }

    def cookies = [identity_cookie, id_token_cookie]

    def public? = self == PUBLIC

    def example? = EXAMPLES.include?(self)

    # Without a FranceConnect+, a visitor would have no way to identify, and
    # neither the public entrance nor the example procedures exist.
    def open? = Settings.france_connect_instances.any?
  end
end
