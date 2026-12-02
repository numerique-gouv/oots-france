# Reads what a submission of France's declaration would change in what the
# directories publish, and keeps it for the console's pages.
#
# One at a time: a second enqueued while one is waiting or running is not
# enqueued at all, so a click during a reading starts nothing.
class CompareDeclarationJob < ApplicationJob
  include GoodJob::ActiveJobExtensions::Concurrency

  queue_as :default

  good_job_control_concurrency_with(total_limit: 1, key: 'compare_declaration')

  def perform = DeclarationKeeping::KeepComparison.call
end
