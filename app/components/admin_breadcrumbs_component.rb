# The last crumb has no link, so the DSFR marks it as current.
#
# `BreadcrumbsComponent` is rendered directly: the `dsfr_breadcrumbs` helper is
# put on ActionView, a ViewComponent does not inherit from it, and the gem's
# component writes its labels in French.
class AdminBreadcrumbsComponent < ViewComponent::Base
  def initialize(trail: [])
    @trail = trail
    super()
  end

  def call
    render(BreadcrumbsComponent.new) do |trail|
      crumbs.each { |label, href| trail.with_breadcrumb(label:, href:) }
    end
  end

  private

  def section = raise(NotImplementedError)

  def sections = [section]

  def home = [t('components.admin_breadcrumbs.admin'), helpers.admin_root_path]

  def crumbs
    walked = [home, *sections, *@trail]

    walked[..-2] + [[walked.last.first, nil]]
  end
end
