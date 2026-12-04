# Erasing the log at its term is this deployment's choice: article 17(4) of the
# implementing regulation keeps it for twelve months without prejudice to a
# longer national term, and requires no erasure. Which lines are past that term
# is `AuditEvent.past_retention`'s to say.
#
# `delete_all` and not `destroy_all`: there is no callback to run, and the
# records are read-only, which `destroy_all` would have to work around.
class PurgeAuditEventsJob < ApplicationJob
  queue_as :default

  def perform = AuditEvent.past_retention.delete_all
end
