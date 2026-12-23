# The public page of available evidence reads this copy and never the
# directories themselves, chapter 3.7 §4 asking clients to « limit unnecessary
# access ».
class DirectorySnapshot < ApplicationRecord
  Absence = Data.define(:code, :failure_code, :failure_detail) do
    def error = CommonServicesError.new(failure_detail, code: failure_code)
  end

  has_many :answers, class_name: 'DirectorySnapshot::Answer', dependent: :delete_all

  scope :taken, -> { where.not(taken_at: nil) }
  scope :failed, -> { where.not(failed_at: nil) }

  def self.current = taken.order(taken_at: :desc).first

  def self.last_failure = failed.order(failed_at: :desc).first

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

  private_class_method def self.stored(absences) = absences.transform_values { |error| [error.code, error.message] }

  # The copy stays as it was: chapter 3.4 §4 has a cache serve stale content
  # when the origin fails.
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
