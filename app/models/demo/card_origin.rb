module Demo
  # The origin the documents page of the demonstration loads the request card
  # from: the deployment's own, as a service provider's portal loads it, except
  # where the deployment is served under `localhost` — a development machine,
  # the suites —, where the loop address stands for it, the same machine for
  # the network and another origin for the browser. The page stays under
  # `localhost`, where FranceConnect+ brings the user back, and the card is
  # framed from an origin that is not its own, as it is on every portal
  # (OOTS-395 RG11). No deployment is served under `localhost`.
  module CardOrigin
    LOCAL = 'localhost'.freeze
    LOOP = '127.0.0.1'.freeze

    module_function

    def url
      uri = URI(Settings.oots_france_url)
      uri.host = LOOP if uri.host == LOCAL
      uri.to_s.delete_suffix('/')
    end
  end
end
