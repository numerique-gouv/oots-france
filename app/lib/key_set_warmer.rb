# Held before they expire, the key sets are never read by a request: as many
# cards as the server has threads, asking for their tokens together right after
# a start or after an idle spell, would otherwise each read them on the threads
# that alone could answer (OOTS-426 RG24, RG25).
module KeySetWarmer
  INTERVAL = JwksFetcher::CACHE_DURATION / 2

  module_function

  def keep_warm
    loop do
      round
      sleep INTERVAL
    end
  end

  def round
    call
  rescue StandardError => e
    Rails.logger.error(LogLine.t('lib.key_set_warmer.round_failed', error: "#{e.class}: #{e.message}"))
  end

  def call(requesters: Directories::EvidenceRequesters.new, key_fetcher: JwksFetcher.new)
    # Only the reading of the registrations holds a database connection: it is
    # given back before the readings of the keys, which can last twenty seconds
    # while the request threads wait for one.
    sets = Rails.application.executor.wrap { key_sets(requesters) }
    sets.each { |url, public_hosts_only| warm(url) { key_fetcher.refresh(url, public_hosts_only:) } }
  end

  def key_sets(requesters)
    entrance_requesters = Demo::Entrance::ALL.filter_map do |entrance|
      warm(entrance.requester_id) { requesters.find(entrance.requester_id) }
    end

    entrance_requesters.to_h { |requester| [requester.jwks_url, requester.public_hosts_only] }
      .merge(PublicAddress.key_set => false)
  end

  def warm(what)
    yield
  rescue StandardError => e
    Rails.logger.error(LogLine.t('lib.key_set_warmer.failed', what:, error: "#{e.class}: #{e.message}"))
    nil
  end
  private_class_method :round, :warm, :key_sets
end
