module Declared
  # What leaves the declaration with some of its combinations: the evidence
  # types no other combination holds, each with its data service — the
  # directories read France's evidence types through its combinations alone,
  # so one left in none would read as never published —, then the requirements
  # nothing names any more (chapter 3.6.3 §3.1: « a complete, internally
  # consistent set of data »).
  #
  # Read twice, the same way: by the confirmation, to name what leaves, and by
  # the removal, to remove it.
  class Pruning
    def initialize(lists)
      @lists = lists
    end

    def departing_types
      @departing_types ||= @lists.flat_map(&:evidence_types).uniq.select do |type|
        (type.evidence_type_lists.map(&:id) - @lists.map(&:id)).empty?
      end
    end

    def departing? = departing_types.any?

    # What leaves is read before anything is destroyed: a list destroyed no
    # longer says which types it held.
    def prune!
      departing = departing_types
      @lists.each(&:destroy!)
      departing.each(&:withdraw!)
      Requirement.unnamed.destroy_all
    end
  end
end
