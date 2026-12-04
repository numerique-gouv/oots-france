class IndexOnlyReceivedRequestsOnRequestId < ActiveRecord::Migration[8.1]
  # The log is written on the path of an incoming message: building the index
  # under a lock would hold up arrivals for as long as it took.
  disable_ddl_transaction!

  def change
    remove_index :audit_events, :request_id, algorithm: :concurrently

    # Partial, because PostgreSQL refuses a btree entry beyond 2,704 bytes and
    # the `requestId` of a received answer, recorded as it arrived, has no
    # bound. `AuditEvent.request_already_received?`, the only reader, searches
    # received requests alone, whose identifier the parser admits as a UUID or
    # not at all (`R-EDM-REQ-S004`).
    add_index :audit_events, :request_id, where: "event_type = 'request_received'", algorithm: :concurrently
  end
end
