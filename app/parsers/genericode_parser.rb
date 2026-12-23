# A code list as OASIS [genericode](http://docs.oasis-open.org/codelist/genericode/doc/oasis-code-list-representation-genericode.html)
# publishes it, which is the form the TDD give theirs (chapter 3.5.1).
#
# Only the root element carries a namespace: the paths here are plain.
#
# A column is asked for by its `ShortName` and found by its `Id`, which is what
# each `Value/@ColumnRef` points at. The lists published with the TDD give both
# the same spelling, where the template chapter 3.1.4 §4.4.3.3 sets for a list of
# provider classifications has « Column Ids MUST in all cases be UUID ».
class GenericodeParser
  def initialize(body)
    @document = Nokogiri::XML(body)
  end

  def names(code_column:, name_column:)
    rows(code_column, name_column).filter_map { |row|
      [row[code_column], row[name_column]] if row[code_column].present? && row[name_column].present?
    }.to_h
  end

  def rows(*columns)
    references = columns.index_with { |column| reference(column) }

    @document.xpath('//SimpleCodeList/Row').map do |row|
      references.transform_values { |id| value(row, id) }
    end
  end

  private

  def reference(short_name)
    @document.xpath('//ColumnSet/Column').find { |column| column.at_xpath('./ShortName')&.text&.strip == short_name }
      &.[]('Id') || short_name
  end

  # Newlines and indentation survive in the published file.
  def value(row, column)
    row.at_xpath('./Value[@ColumnRef=$column]/SimpleValue', nil, column:)&.text&.squish
  end
end
