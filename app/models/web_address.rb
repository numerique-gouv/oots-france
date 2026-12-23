# `openable?` — can a browser be pointed at this at all? It admits `http` as
# well as `https`, because the console archives what a correspondent wrote
# rather than sending anyone there, and an address France refuses to follow is
# exactly the one a dispute will be about.
#
# `secure?` — is this what chapter 4.9 §4 allows? « specify secure HTTP
# ("https://") as transport. The use of "http://" URIs is not allowed. » An
# address the chapter forbids is shown as the text it already is, and never
# offered as a step of the journey.
#
# Neither vets what follows the scheme: nothing here fetches the address, and
# what a correspondent published is recorded as declared.
class WebAddress
  SCHEMES = %w[http https].freeze
  SECURE_SCHEME = 'https'.freeze

  def initialize(declared)
    @declared = declared.to_s
  end

  def openable? = scheme.in?(SCHEMES) && uri&.host.present?

  def secure? = scheme == SECURE_SCHEME

  # What this deployment accepts where chapter 4.9 asks for `https://`: the
  # secure scheme, or `http://` where this deployment itself runs without TLS —
  # the local loop and continuous integration, whose own preview addresses are
  # then in `http://` and come back as such.
  def admitted? = secure? || (scheme == 'http' && Settings.without_tls?)

  private

  attr_reader :declared

  def uri
    return @uri if defined?(@uri)

    @uri = URI.parse(declared)
  rescue URI::InvalidURIError
    @uri = nil
  end

  def scheme = uri&.scheme&.downcase
end
