module ApplicationHelper
  # Both correlation identifiers are UUIDs — 36 characters — and a listing that
  # carries the two of them side by side has nothing left for the columns an
  # operator reads first. The tail is what one actually compares between two
  # rows; the whole identifier stays one hover away, and is written out in full
  # on the page the link leads to.
  ABBREVIATED_IDENTIFIER_LENGTH = 6

  def abbreviated_identifier(identifier) = "…#{identifier.to_s.last(ABBREVIATED_IDENTIFIER_LENGTH)}"

  REPOSITORY_ADDRESS = 'https://github.com/numerique-gouv/oots-france'.freeze

  def repository_address = REPOSITORY_ADDRESS

  # The one way to reach the team: an address, and no form.
  TEAM_MAIL_ADDRESS = 'mailto:oots@numerique.gouv.fr'.freeze

  def team_mail_address = TEAM_MAIL_ADDRESS

  # A link opened in a new window, announced in its title the way the DSFR's
  # link component asks: the visible text first, which RGAA test 6.1.5 wants
  # the accessible name to contain. `announced` replaces that text when the
  # title says more of the destination, and starts with it.
  def new_window_link(text, address, announced: text, **)
    link_to text, address, target: '_blank', rel: 'noopener',
      title: t('helpers.application_helper.new_window', link: announced), **
  end

  # An address the console holds and an operator will want to open — the
  # Semantic Repository's name for an evidence type, the preview space a
  # correspondent points at — rather than thirty characters to copy by hand.
  #
  # The scheme is vetted and not assumed: both come from a received message, so
  # they are whatever the correspondent wrote, and `link_to` escapes the HTML
  # without looking at the scheme — `javascript:…` in an `href` runs on our own
  # origin. What a browser cannot open reads as the plain text it already was.
  #
  # Small, both callers showing it in a cell of a detail table.
  def external_link(address)
    return address unless opens_in_a_browser?(address)

    new_window_link address, address, class: 'fr-link fr-link--sm'
  end

  private

  def opens_in_a_browser?(address) = WebAddress.new(address).openable?
end
