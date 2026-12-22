# The host, never the whole address: Faraday writes that address into the
# message of a status, and the path or the query a service provider declared may
# carry a secret, here handed to a caller not yet authenticated.
module RequesterKeySet
  # A callback and not a resolved set: the verifier asks again with
  # `invalidate` when the `kid` is absent, which is what lets a requester
  # rotate its keys without waiting for our cache to expire. A requester
  # carrying its keys is read at no address.
  def self.for(requester, key_fetcher:)
    lambda do |options|
      requester.key_set || reading(requester.jwks_url) do
        key_fetcher.call(requester.jwks_url, force: options[:invalidate], public_hosts_only: requester.public_hosts_only)
      end
    end
  end

  # A key set that is not JSON is told apart here, where it is known to come
  # from the requester's server and not from its token. Raised without its
  # cause, which still holds Faraday's message.
  def self.reading(url)
    yield
  rescue JSON::ParserError, Faraday::Error => e
    raise UnusableKeySetError, reason(e, URI.parse(url).hostname), cause: nil
  end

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
