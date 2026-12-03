# Rails refuses to route an address whose path decodes to bytes that are not
# UTF-8, raising before the route reaches its controller. Under `/api/v1/` the
# caller still receives the refusal of the requester contract, the one a null
# character in the same segment receives.
class UnreadableContractPath
  PREFIX = '/api/v1/'.freeze

  def initialize(app)
    @app = app
  end

  def call(env)
    @app.call(env)
  rescue ActionController::BadRequest
    raise unless unreadable_contract_path?(env['PATH_INFO'])

    UnreadablePathsController.action(:show).call(env)
  end

  private

  # The decoding `ActionDispatch::Journey::Router` applies to a path segment.
  def unreadable_contract_path?(path)
    path.start_with?(PREFIX) && !CGI.unescapeURIComponent(path).force_encoding(Encoding::UTF_8).valid_encoding?
  end
end
