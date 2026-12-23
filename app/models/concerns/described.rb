# English is the one language every entry of the catalogue carries. Past the
# two this application is read in, the first the directory published wins,
# which is its own order and not chance.
module Described
  extend ActiveSupport::Concern

  def self.preferred_languages = I18n.locale == :en ? %w[EN FR] : %w[FR EN]

  def label(languages: Described.preferred_languages) = in_preferred_language(descriptions, languages)

  # A passage in another language than the page's carries its own `lang`,
  # failing which a screen reader pronounces English as French (RGAA 8.7).
  def label_language(languages: Described.preferred_languages) = chosen_language_in(descriptions, languages)

  private

  def chosen_language_in(published, languages = Described.preferred_languages)
    (languages & published.keys).first || published.keys.first
  end

  def in_preferred_language(published, languages = Described.preferred_languages)
    published[chosen_language_in(published, languages)]
  end
end
