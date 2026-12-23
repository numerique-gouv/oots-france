module LogLine
  def self.t(key, **) = I18n.t(key, **, locale: I18n.default_locale)

  # For a call whose failures are written to the log and never shown: the
  # sentences it composes come out in the log's language.
  def self.speaking(&) = I18n.with_locale(I18n.default_locale, &)

  def self.one_line(text) = text.to_s.scrub.delete("\0").gsub(/[[:cntrl:]\u2028\u2029]/) { |c| c.dump[1..-2] }
end
