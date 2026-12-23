class JournalBreadcrumbsComponent < AdminBreadcrumbsComponent
  private

  def section
    [t('admin.journal.events.index.title'), helpers.admin_journal_root_path]
  end
end
