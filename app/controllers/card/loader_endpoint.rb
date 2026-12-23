module Card
  # Each file sits at an address whose content never changes, so that the portal pins it by its
  # digest (Subresource Integrity): a new loader is a new version, at an address of its own.
  #
  # Read from any origin: a script loaded with `integrity` is fetched in CORS mode, and the digest
  # is checked only on a response the page may read.
  class LoaderEndpoint
    VERSIONS = %w[v1.2.0].freeze

    CURRENT_VERSION = VERSIONS.last

    TYPES = { 'js' => 'text/javascript; charset=utf-8', 'css' => 'text/css; charset=utf-8' }.freeze

    HEADERS = { 'access-control-allow-origin' => '*', 'cache-control' => 'public, max-age=31536000, immutable' }.freeze

    def self.file(version, extension) = Rails.root.join("app/javascript/card_loader/#{version}.#{extension}")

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
