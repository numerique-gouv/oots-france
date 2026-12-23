# Sent as the `Accept-Version` header of a query and echoed by the service in
# the `SpecificationIdentifier` slot of its answer (chapter 3.6.2). Distinct
# from `EdmSpecification`, which versions the messages exchanged with a
# correspondent: the two move independently.
module CommonServicesSpecification
  IDENTIFIER = 'oots-cs:v2.0'.freeze

  # Asked once of an instance that refuses `IDENTIFIER`. Chapter 3.6.2 §2.6 has
  # such an instance answer with an invalid-request exception, and says nothing
  # of what the client does next. Italy's
  # acceptance instance answers this line alone, and refuses a list of versions.
  FALLBACK = 'oots-cs:v1.2'.freeze

  MEDIA_TYPE = 'application/x-ebrs+xml'.freeze
end
