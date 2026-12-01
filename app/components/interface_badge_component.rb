# The version of the Common Services interface a directory answered in: the
# one France asks for first, or the fallback an instance refusing it is asked
# again under.
#
# A `<p>` carrying the DSFR badge classes rather than `DsfrComponent::BadgeComponent`,
# whose options have no way to add `fr-badge--no-icon`.
class InterfaceBadgeComponent < ViewComponent::Base
  def initialize(version:)
    @version = version
    super()
  end

  def call
    tag.p(class: 'fr-badge fr-badge--sm fr-badge--info fr-badge--no-icon') do
      t('components.interface_badge.label', version: @version.delete_prefix('oots-cs:v'))
    end
  end
end
