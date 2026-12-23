module Demo
  # Under `localhost` — a development machine, the suites — the loop address
  # stands for the deployment's origin: the same machine for the network and
  # another origin for the browser, so that the card is framed from an origin
  # that is not its own, as it is on every portal (OOTS-395 RG11). The page stays
  # under `localhost`, where FranceConnect+ brings the user back.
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
