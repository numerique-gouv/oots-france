# `ActiveModel::Type::Date` answers nil for a string it cannot read, and `params.permit` drops a
# permitted key whose value has the wrong shape — an array where a string was expected. Neither
# leaves any trace, so without the copy of what was submitted a criterion the page cannot honour
# would silently widen the listing instead of narrowing it.
module SubmittedCriteria
  extend ActiveSupport::Concern

  included do
    validate :reject_unreadable_criteria
  end

  class_methods do
    def validates_country_code
      validates :country_code, format: { with: /\A[A-Za-z]{2}\z/, message: :format }, allow_blank: true
    end

    # Derived rather than restated: forgetting a criterion in a second list silences it without a
    # word.
    def permitted = attribute_names.map(&:to_sym)

    def from(params)
      new(
        **params.permit(*permitted).to_h.symbolize_keys,
        submitted: params.to_unsafe_h.symbolize_keys.slice(*permitted),
      )
    end
  end

  attr_reader :submitted

  def initialize(submitted: {}, **attributes)
    @submitted = submitted
    super(**attributes)
  end

  def to_query(overrides = {})
    attributes.symbolize_keys.compact_blank.merge(overrides)
  end

  # Holds for `:string` and `:date`, which come back nil when unreadable.
  # `ActiveModel::Type::Integer` reads what it cannot make sense of as zero, so a filter carrying one
  # checks it itself, and a `:boolean` attribute would need the same care.
  def unreadable?(name) = submitted[name].present? && public_send(name).blank?

  private

  def reject_unreadable_criteria
    self.class.permitted.each { |name| errors.add(name, :unreadable) if unreadable?(name) }
  end
end
