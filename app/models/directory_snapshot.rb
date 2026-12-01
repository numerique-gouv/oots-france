# What the Evidence Broker and the Data Service Directory of production
# published, as the public page of available evidence reads it — never the
# directories themselves, chapter 3.7 §4 asking clients to « limit unnecessary
# access ».
#
# One row per attempt: a successful one carries `taken_at` and its answers, a
# failed one `failed_at` and what made it fail. Only the last success and the
# failure following it are kept, which is all the page says.
#
# A success also keeps which countries were not read from the deployment's
# instance (`own_instances`) — those running their own, and those whose
# record could not be read —, and those whose instance could not be read
# (`absences`): the copy is taken without them, and the page says so.
class DirectorySnapshot < ApplicationRecord
  # A member state the copy was taken without, and what made its instance
  # unreadable.
  Absence = Data.define(:code, :failure_code, :failure_detail) do
    def error = CommonServicesError.new(failure_detail, code: failure_code)
  end

  has_many :answers, class_name: 'DirectorySnapshot::Answer', dependent: :delete_all

  scope :taken, -> { where.not(taken_at: nil) }
  scope :failed, -> { where.not(failed_at: nil) }

  def self.current = taken.order(taken_at: :desc).first

  # A success erases every failure before it, so whatever failure remains came
  # after the copy on display.
  def self.last_failure = failed.order(failed_at: :desc).first

  # In one transaction, so that a reader sees the previous copy or this one,
  # never half of each.
  def self.record!(sweep, taken_at:)
    transaction do
      snapshot = create!(taken_at:, own_instances: sweep.own_instances, absences: stored(sweep.absences))
      rows = sweep.answers.map do |key, answer|
        { directory_snapshot_id: snapshot.id, key:, body: answer.body, specification: answer.specification }
      end
      Answer.insert_all!(rows) if rows.any? # rubocop:disable Rails/SkipsModelValidations
      where.not(id: snapshot.id).delete_all

      snapshot
    end
  end

  # `{ 'IT' => CommonServicesError }` as `{ 'IT' => [code, message] }`, the
  # shape the column keeps.
  private_class_method def self.stored(absences) = absences.transform_values { |error| [error.code, error.message] }

  # The copy stays as it was: chapter 3.4 §4 has a cache serve stale content
  # when the origin fails. The deployment's instance failing leaves every
  # country unread, which a copy would show as publishing nothing for a reason
  # that is not one; a member state's own instance failing leaves that one
  # alone unread, and the copy is taken without it (`absences`).
  def self.record_failure!(code:, detail:, failed_at:)
    transaction do
      failed.delete_all
      create!(failed_at:, failure_code: code, failure_detail: detail)
    end
  end

  def answer(key) = answers.find_by!(key:)

  def absences
    super.sort.map { |code, (failure_code, failure_detail)| Absence.new(code:, failure_code:, failure_detail:) }
  end

  def absence(code) = absences.find { |absence| absence.code == code }
end
