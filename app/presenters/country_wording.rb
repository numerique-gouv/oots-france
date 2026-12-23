# The article a country carries is published with its name — « Belgique (la) »,
# « Luxembourg (le) », « Pays-Bas (les) », « Chypre » with none — and it is what
# decides the preposition. Guessing one from the name instead would be wrong on
# every country the list spells differently from its gender.
class CountryWording
  # The apostrophe is straight in some entries of the list and curly in others,
  # hence the key without it.
  PREPOSITIONS = { 'la' => 'en', 'l' => 'en', 'le' => 'au', 'les' => 'aux' }.freeze
  DEFAULT_PREPOSITION = 'à'.freeze

  OF = { 'la' => 'de la ', 'l' => "de l'", 'le' => 'du ', 'les' => 'des ' }.freeze
  DEFAULT_OF = 'de '.freeze

  def initialize(names:, articles:)
    @names = names
    @articles = articles
  end

  # A country the code list does not name is said by its code: the list is
  # published by the Commission and the catalogue by the member states, so
  # nothing guarantees that one names everything the other declares.
  def named(code) = @names[code].presence || code

  def in(code)
    I18n.t('presenters.country_wording.in',
      preposition: PREPOSITIONS.fetch(article_key(code), DEFAULT_PREPOSITION), country: named(code))
  end

  def of(code)
    I18n.t('presenters.country_wording.of', of: OF.fetch(article_key(code), DEFAULT_OF), country: named(code))
  end

  def by(code) = I18n.t('presenters.country_wording.by', country: attributed(code)).squish

  def declaration(labels:, country:, requirements: nil)
    I18n.t('presenters.country_wording.declaration',
      under: under(labels.uniq), by: by(country), requiring: requiring(requirements))
  end

  private

  def article(code) = I18n.locale == :fr ? @articles[code].to_s : ''

  def article_key(code) = article(code).delete("'’")

  def attributed(code)
    elided = article(code).end_with?("'", '’')

    "#{article(code)}#{' ' unless elided}#{named(code)}"
  end

  def under(labels)
    return '' if labels.empty?

    I18n.t('presenters.country_wording.under',
      count: labels.size,
      labels: labels.map { |label| I18n.t('presenters.country_wording.quoted', label:) }.to_sentence)
  end

  def requiring(count)
    return '' if count.nil?
    return I18n.t('presenters.country_wording.requiring.none') if count.zero?

    I18n.t('presenters.country_wording.requiring.some',
      requirements: I18n.t('admin.common_services.requirements.count', count:).downcase)
  end
end
