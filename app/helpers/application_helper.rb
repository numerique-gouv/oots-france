module ApplicationHelper
  ABBREVIATED_IDENTIFIER_LENGTH = 6

  def abbreviated_identifier(identifier) = "…#{identifier.to_s.last(ABBREVIATED_IDENTIFIER_LENGTH)}"

  REPOSITORY_ADDRESS = 'https://github.com/numerique-gouv/oots-france'.freeze

  def repository_address = REPOSITORY_ADDRESS

  TEAM_MAIL_ADDRESS = 'mailto:oots@numerique.gouv.fr'.freeze

  def team_mail_address = TEAM_MAIL_ADDRESS

  # Announced in its title the way the DSFR's link component asks: the visible text first, which
  # RGAA test 6.1.5 wants the accessible name to contain.
  def new_window_link(text, address, announced: text, **)
    link_to text, address, target: '_blank', rel: 'noopener',
      title: t('helpers.application_helper.new_window', link: announced), **
  end

  # The scheme is vetted and not assumed: the address comes from a received message, and `link_to`
  # escapes the HTML without looking at the scheme — `javascript:…` in an `href` runs on our own
  # origin.
  def external_link(address)
    return address unless opens_in_a_browser?(address)

    new_window_link address, address, class: 'fr-link fr-link--sm'
  end

  private

  def opens_in_a_browser?(address) = WebAddress.new(address).openable?
end
