class Declaration
  # What a submission would change in what the directories publish, in three
  # groups: the objects it would add, those it would modify — each element with
  # what is published and what would replace it —, and those it would remove,
  # chapter 3.6.3 §3.1 having a submission replace everything a member state
  # published.
  #
  # Objects are matched by business identifier, never by `registry_object_id`:
  # the TDD promise nothing of the `id` an answer gives an object staying the
  # same, and the base's is its own.
  class Difference < Data.define(:added, :changed, :removed)
    # One object present on both sides, and the elements whose value differs,
    # each as `[published, declared]`.
    Change = Data.define(:entry, :elements)

    def self.between(published, declared)
      before, after = [published, declared].map { |declaration| indexed(declaration) }

      new(
        added: after.except(*before.keys).values,
        changed: before.keys.intersection(after.keys).filter_map { |key| change(before[key], after[key]) },
        removed: before.except(*after.keys).values,
      )
    end

    def self.indexed(declaration) = declaration.entries.index_by { |entry| [entry.class, entry.key] }

    def self.change(before, after)
      published = before.published
      elements = after.published.reject { |element, value| published[element] == value }
        .to_h { |element, value| [element, [published[element], value]] }

      Change.new(after, elements) unless elements.empty?
    end

    def none? = [added, changed, removed].all?(&:empty?)
  end
end
