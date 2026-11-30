module Declared
  # What the seven tables share: each stores one kind of `Declaration` entry,
  # under the columns that bear the entry's own names, and adds the links the
  # entry expresses by business identifier.
  module Record
    extend ActiveSupport::Concern

    class_methods do
      def entry_class = Declaration.const_get(name.demodulize)

      def for_declaration = order(:id)

      def write(entry, written) = create!(**entry.published.slice(*column_names.map(&:to_sym)), **linked(entry, written))

      def linked(_entry, _written) = {}
    end

    def to_declaration = self.class.entry_class.new(**attributes.symbolize_keys.slice(*self.class.entry_class.members), **links)

    private

    def links = {}
  end
end
