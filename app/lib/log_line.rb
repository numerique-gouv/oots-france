# A line of the application log, always written in the default locale: it is
# read by whoever runs the deployment, whatever language the browser whose
# request wrote it had chosen.
module LogLine
  def self.t(key, **) = I18n.t(key, **, locale: I18n.default_locale)

  # For a call whose failures are written to the log and never shown: the
  # sentences it composes come out in the log's language.
  def self.speaking(&) = I18n.with_locale(I18n.default_locale, &)

  # One log line, whatever a third party put in the text: each control
  # character is written as its escape rather than as itself, a null character
  # is dropped and what is not UTF-8 replaced.
  def self.one_line(text) = text.to_s.scrub.delete("\0").gsub(/[[:cntrl:]\u2028\u2029]/) { |c| c.dump[1..-2] }
end
