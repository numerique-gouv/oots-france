class DirectoryValueComponent < ViewComponent::Base
  # The mark is interpolated into a sentence — « From X, for the procedure Y »
  # — and the newline ending its template would land between the value and the
  # comma that follows it, which a browser renders as a space before the
  # punctuation.
  strip_trailing_whitespace

  # A passage in another language than the page's carries its own `lang`,
  # failing which a screen reader pronounces English as French (RGAA 8.7).
  def initialize(lang: nil)
    @lang = lang
    super()
  end

  # Nothing rather than an empty attribute where the caller does not know it:
  # `lang=""` declares the language unknown and overrides what the paragraph
  # around it says, where an absent attribute lets the value inherit it.
  def lang = @lang.presence

  def label = t('components.directory_value.label')

  def meaning = t('components.directory_value.meaning')
end
