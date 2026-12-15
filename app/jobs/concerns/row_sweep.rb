# The run's error carries the count alone, never a row's message: nothing
# guarantees that message holds no personal data, and GoodJob keeps the run's
# error for every administrator to read. The cause of each row is in the log.
module RowSweep
  class RowsFailed < StandardError; end

  private

  def row_failed(log_line)
    Rails.logger.error(log_line)
    @failed_rows = failed_rows + 1
  end

  def fail_if_rows_failed
    raise RowsFailed, I18n.t('jobs.row_sweep.rows_failed', count: failed_rows) if failed_rows.positive?
  end

  def failed_rows = @failed_rows || 0
end
