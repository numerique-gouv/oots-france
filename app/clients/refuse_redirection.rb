# Faraday response middleware: a `3XX` is a failure, as `raise_error` makes a
# `4XX` or `5XX` one. Faraday follows no redirection, and without this one would
# pass for a success — a delivery settled although nothing was accepted, a key
# set read off the body of a redirection.
class RefuseRedirection < Faraday::Middleware
  REDIRECTION = 300..399

  def on_complete(env)
    return unless REDIRECTION.cover?(env.status)

    raise RedirectionError.new(I18n.t('clients.refuse_redirection.redirected', status: env.status), { status: env.status })
  end
end
