class DeclarationBreadcrumbsComponent < AdminBreadcrumbsComponent
  private

  def section
    [t('components.declaration_breadcrumbs.declaration'), helpers.admin_declaration_root_path]
  end
end
