# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc,
  # The user's answers to the questions of the Data Service Directory, which may
  # describe the subject as the token does.
  :providerClassification,
  # The same answers, which the request card posts as parameters; the tokens it
  # posts beside them, `token` and every `tokens[<exchange>]`, fall under `:token`.
  :answers,
  # The criteria of the search by subject, which the journal keeps only encrypted.
  :family_name, :given_name, :date_of_birth, :legal_person_identifier,
  # The authorization code FranceConnect+ returns the user with, which the
  # request log would otherwise write in clear on the return address. Anchored,
  # where every entry above matches a substring: a bare `:code` would take
  # `procedureCode` and `countryCode` with it, and the support of FranceConnect asks
  # for the `state` and the call's parameters to be readable.
  /\Acode\z/,
  # The address and the file name the visitor of the example procedure types,
  # which the request log would keep where the procedure keeps nothing.
  /\Aexample_application_form\.(street|postal_code|city|diploma_file)\z/
]
