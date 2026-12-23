# The DSFR header, with the labels its gem writes in French translated, and the
# language selector in its tools beside the quick access links, where the
# DSFR's `header-tools.ejs` places it.
class SiteHeaderComponent < DsfrComponent::HeaderComponent
  def initialize(badge: nil, **)
    @badge = badge
    super(**)
  end

  private

  attr_reader :badge

  # The selector is on every page, and the menu is what carries it below the
  # DSFR's large breakpoint.
  def with_tools? = true

  def with_menu? = true
end
