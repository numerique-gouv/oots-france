# The declaration France keeps in its base, one table per kind of object of the
# combined submission (chapter 3.6.3 §3.5; the objects are those of 3.2.5
# §5.2 and 3.1.6 §6.3). `Declaration` is what the
# application reads and writes; these records only store it.
module Declared
  # In the order a declaration is written: each kind after those it links to.
  WRITING_ORDER = %i[requirements evidence_types evidence_providers access_services reference_frameworks
                     evidence_type_lists data_services].freeze

  def self.table_name_prefix = 'declared_'

  def self.model(kind) = const_get(kind.to_s.classify)

  def self.write(declaration)
    WRITING_ORDER.each_with_object({}) do |kind, written|
      written[kind] = declaration.public_send(kind).to_h { |entry| [entry.key, model(kind).write(entry, written)] }
    end
  end
end
