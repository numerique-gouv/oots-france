module Demo
  # Each entrance keeps its journey and its identity apart, so that one browser
  # walking several keeps them apart. Its requester SIRET is fictitious, so that
  # the journal tells a visitor's requests from an agent's by the requester
  # alone; distinct from `FRENCH_PROVIDER_ID`: the procedure plays C1 where that
  # one plays C4, two roles the TDD separate.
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

    def self.named(name) = ALL.find { |entrance| entrance.name == name.to_s } || CONSOLE

    def self.requester?(id) = ALL.any? { |entrance| entrance.requester_id == id }

    def cookies = [identity_cookie, id_token_cookie]

    def public? = self == PUBLIC

    def example? = EXAMPLES.include?(self)

    def open? = Settings.france_connect_instances.any?
  end
end
