# A window that shows a document rather than a page of this application — the
# evidence the request card opens — has no icon declared, and the browser asks
# the origin for `/favicon.ico`, which the application does not route. Answered
# here as the routing would in production, so that the test server does not
# fail the scenario on that `RoutingError`.
class UndeclaredFavicon
  def initialize(app)
    @app = app
  end

  def call(env)
    return [404, { 'content-type' => 'text/plain' }, []] if env['PATH_INFO'] == '/favicon.ico'

    @app.call(env)
  end
end

Capybara.app = UndeclaredFavicon.new(Capybara.app)
