# A token a registered service provider presented, kept until it expires: the
# same `jti` under the same issuer is refused a second time, whatever the first
# call became. Chapter 1 §7.9 asks the national link for a protection
# « equivalent to or better than that provided by eDelivery Message Exchange »,
# whose messages each carry a unique `MessageId`.
#
# Held in the database, behind a unique index, rather than in a cache: several
# processes serve the same routes, and only the index settles two presentations
# racing: `ON CONFLICT DO NOTHING` inserts no row for the second.
class PresentedToken < ApplicationRecord
  # Expired, a token is refused whatever this table holds, so its row has
  # nothing left to prove.
  def self.consume(requester_id:, jti:, expires_at:, now:)
    where(expires_at: ...now).delete_all

    insert({ requester_id:, jti:, expires_at: }, unique_by: %i[requester_id jti], returning: :id).any? # rubocop:disable Rails/SkipsModelValidations
  end
end
