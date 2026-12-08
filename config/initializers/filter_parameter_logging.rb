# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc,
  # The user's answers to the questions of the Data Service Directory, which may
  # describe the subject as the token does.
  :classificationFournisseur,
  # The same answers, and the tokens a portal sealed for the request card —
  # `jeton` and every `jetons[<exchange>]` —, which the card posts as
  # parameters: the beneficiary token names the user.
  :reponses, :jeton,
  # The criteria of the search by subject, which the journal keeps only encrypted.
  :family_name, :given_name, :date_of_birth, :legal_person_identifier,
  # The authorization code FranceConnect+ returns the user with, which the
  # request log would otherwise write in clear on the return address. Anchored,
  # where every entry above matches a substring: a bare `:code` would take
  # `codeDemarche` and `codePays` with it, and the support of FranceConnect asks
  # for the `state` and the call's parameters to be readable.
  /\Acode\z/
]
