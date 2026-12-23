class Declaration
  # Chapter 3.6.3 §3.1 has a submission replace everything a member state
  # published. Objects are matched by business identifier, never by the `id` an
  # answer gives them: the TDD promise nothing of it staying the same.
  class Difference < Data.define(:added, :changed, :removed)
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
      published = before.to_h
      elements = after.to_h.reject { |element, value| published[element] == value }
        .to_h { |element, value| [element, [published[element], value]] }

      Change.new(after, elements) unless elements.empty?
    end

    def none? = [added, changed, removed].all?(&:empty?)
  end
end
