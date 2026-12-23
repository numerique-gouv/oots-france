module DevelopersHelper
  # Classes rather than `style` attributes, which the content security policy
  # refuses; `developers.css` colours the classes.
  def highlighted_code(code, language)
    lexer = Rouge::Lexer.find(language.to_s)
    return code unless lexer

    sanitize(Rouge::Formatters::HTML.new.format(lexer.lex(code)), tags: %w[span], attributes: %w[class])
  end
end
