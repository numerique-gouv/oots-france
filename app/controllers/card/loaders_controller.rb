module Card
  # The loader a portal places in its page: a script at an address whose
  # content never changes, so that the portal pins it by its digest (RG3,
  # Subresource Integrity). A new loader is a new version, served beside the
  # old ones.
  #
  # Readable from any origin: a script loaded with `integrity` is fetched in
  # CORS mode, and the digest is checked only on a response the page may read.
  class LoadersController < ApplicationController
    # Rails refuses to answer JavaScript to a cross-origin GET, against a page
    # of another site reading a script it renders: this one is the same file
    # for everyone, and reading it from another site is its purpose.
    skip_forgery_protection

    VERSIONS = { 'v1.0.0' => Rails.root.join('app/javascript/card_loader/v1.0.0.js') }.freeze

    # What a portal writes in `integrity`.
    def self.integrity(version) = "sha384-#{Digest::SHA384.base64digest(VERSIONS.fetch(version).read)}"

    def show
      response.set_header('Access-Control-Allow-Origin', '*')
      response.set_header('Cache-Control', 'public, max-age=31536000, immutable')
      send_file VERSIONS.fetch(params[:version]), type: 'text/javascript', disposition: :inline
    end
  end
end
