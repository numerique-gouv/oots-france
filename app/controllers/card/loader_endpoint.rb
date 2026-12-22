module Card
  # The loader a portal places in its page: a script, and the stylesheet that
  # hides the portal's field until the script decides, each at an address whose
  # content never changes, so that the portal pins it by its digest (OOTS-351 RG3,
  # Subresource Integrity). A new loader is a new version, at an address of its
  # own; until the system is in service, the previous one is withdrawn.
  #
  # A Rack endpoint and not a controller: it is the same file for everyone, read
  # from any origin — a script loaded with `integrity` is fetched in CORS mode,
  # and the digest is checked only on a response the page may read —, and
  # nothing of a controller's request handling has anything to do with it.
  class LoaderEndpoint
    VERSIONS = %w[v1.2.0].freeze

    # The newest one, which a portal starting today takes.
    CURRENT_VERSION = VERSIONS.last

    TYPES = { 'js' => 'text/javascript; charset=utf-8', 'css' => 'text/css; charset=utf-8' }.freeze

    HEADERS = { 'access-control-allow-origin' => '*', 'cache-control' => 'public, max-age=31536000, immutable' }.freeze

    def self.file(version, extension) = Rails.root.join("app/javascript/card_loader/#{version}.#{extension}")

    # What a portal writes in `integrity`.
    def self.integrity(version, extension = 'js')
      "sha384-#{Digest::SHA384.base64digest(file(version, extension).read)}"
    end

    def self.call(env)
      asked = env['action_dispatch.request.path_parameters']
      extension = asked[:extension]

      [200, HEADERS.merge('content-type' => TYPES.fetch(extension)), [file(asked[:version], extension).read]]
    end
  end
end
