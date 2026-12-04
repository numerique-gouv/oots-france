module Card
  # The loader a portal places in its page: a script at an address whose
  # content never changes, so that the portal pins it by its digest (RG3,
  # Subresource Integrity). A new loader is a new version, served beside the
  # old ones.
  #
  # A Rack endpoint and not a controller: it is the same file for everyone, read
  # from any origin — a script loaded with `integrity` is fetched in CORS mode,
  # and the digest is checked only on a response the page may read —, and
  # nothing of a controller's request handling has anything to do with it.
  class LoaderEndpoint
    VERSIONS = { 'v1.0.0' => Rails.root.join('app/javascript/card_loader/v1.0.0.js') }.freeze

    HEADERS = {
      'content-type' => 'text/javascript; charset=utf-8',
      'access-control-allow-origin' => '*',
      'cache-control' => 'public, max-age=31536000, immutable',
    }.freeze

    # What a portal writes in `integrity`.
    def self.integrity(version) = "sha384-#{Digest::SHA384.base64digest(VERSIONS.fetch(version).read)}"

    def self.call(env)
      [200, HEADERS.dup, [VERSIONS.fetch(env['action_dispatch.request.path_parameters'][:version]).read]]
    end
  end
end
