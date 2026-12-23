# Faraday follows no redirection, and without this middleware one would pass for
# a success — a delivery settled although nothing was accepted, a key set read
# off the body of a redirection.
class RefuseRedirection < Faraday::Middleware
  REDIRECTION = 300..399

  def on_complete(env)
    return unless REDIRECTION.cover?(env.status)

    raise RedirectionError.new(I18n.t('clients.refuse_redirection.redirected', status: env.status), { status: env.status })
  end
end
