# What a failed reading of the key set a registration declares becomes, for the
# French service provider and the log: the host, never the whole address.
# Faraday writes that address into the message of a status, and the path or the
# query a service provider declared may carry a secret, here handed to a caller
# not yet authenticated.
module RequesterKeySet
  # Raised without its cause, which still holds Faraday's message.
  def self.reading(url)
    yield
  rescue JSON::ParserError, Faraday::Error => e
    raise UnusableKeySetError, reason(e, URI.parse(url).hostname), cause: nil
  end

  # A redirection, an internal host and an abandoned reading already say
  # themselves without the address; a transport error names the host and the port alone.
  def self.reason(error, host)
    case error
    when JSON::ParserError then I18n.t('clients.requester_key_set.unreadable')
    when RedirectionError, InternalHostError, AbandonedReadingError then error.message
    else
      status = error.response_status
      return I18n.t('clients.requester_key_set.refused', host:, status:) if status

      I18n.t('clients.requester_key_set.unreachable', host:, error: error.message)
    end
  end
  private_class_method :reason
end
