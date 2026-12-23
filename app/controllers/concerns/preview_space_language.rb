module PreviewSpaceLanguage
  extend ActiveSupport::Concern
  include ChosenLanguage

  # The return from FranceConnect+ included: an error rendered for it speaks the space's language.
  PATHS = %r{\A/previsualisation(?:/|_franceconnect/retour_connexion\z)}

  FALLBACK = :en

  included do
    before_action :vary_with_accepted_language
  end

  def self.covers?(path) = PATHS.match?(path.to_s)

  # A cache must be told the page varies with that header (RFC 9110 §12.5.5).
  def self.vary(response)
    response.headers['Vary'] = [response.headers['Vary'].presence, 'Accept-Language'].compact.join(', ')
  end

  def self.read(cookies, accept_language)
    ChosenLanguage.chosen(cookies) || ChosenLanguage.accepted(accept_language) || FALLBACK
  end

  private

  def page_language = PreviewSpaceLanguage.read(cookies, request.accept_language)

  def vary_with_accepted_language = PreviewSpaceLanguage.vary(response)
end
