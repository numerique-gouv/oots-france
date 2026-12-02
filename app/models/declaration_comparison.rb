# The last reading of what a submission of the declaration would change in
# what the directories publish for France, as the console shows it: the
# reading sweeps the Evidence Broker's catalogue requirement by requirement,
# too much to repeat at each page, so an administrator launches it and the
# pages show the one kept, with its time.
#
# One row: a reading replaces the one before, whether it read the directories
# or failed to. `differences` names each object a submission would add, modify
# or remove — its group, its kind and its business identifier —, which is all
# the pages say of it; the elements that differ are the command's to show.
class DeclarationComparison < ApplicationRecord
  GROUPS = %w[added changed removed].freeze

  def self.current = order(:id).last

  def self.record!(difference, read_at:)
    differences = GROUPS.flat_map do |group|
      difference.public_send(group).map do |found|
        entry = found.is_a?(Declaration::Difference::Change) ? found.entry : found
        { 'group' => group, 'kind' => Declaration::KINDS.find { |kind| Declaration.const_get(kind.to_s.classify) == entry.class }.to_s, 'key' => entry.key }
      end
    end

    replace!(read_at:, differences:)
  end

  def self.record_failure!(detail, failed_at:) = replace!(failed_at:, failure_detail: detail)

  def self.replace!(**)
    transaction do
      delete_all
      create!(**)
    end
  end
  private_class_method :replace!

  def failed? = failed_at.present?

  def up_to_date? = !failed? && differences.empty?

  def count = differences.size

  # An evidence type the directories do not publish, its data service with
  # it: a submission would add them.
  def unpublished?(classification, service) = touches?('added', classification, service)

  # One the directories publish otherwise than the base declares it.
  def published_otherwise?(classification, service) = !unpublished?(classification, service) && touches?('changed', classification, service)

  private

  def touches?(group, classification, service)
    differences.any? do |found|
      found['group'] == group &&
        ((found['kind'] == 'evidence_types' && found['key'] == classification) || (found['kind'] == 'data_services' && found['key'] == service))
    end
  end
end
