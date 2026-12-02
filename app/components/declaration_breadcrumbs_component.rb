# The trail the pages of France's declaration hang from.
class DeclarationBreadcrumbsComponent < AdminBreadcrumbsComponent
  private

  def section = [t('components.declaration_breadcrumbs.declaration'), helpers.admin_french_declaration_root_path]
end
