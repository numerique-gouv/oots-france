# What answers an error no action rendered itself, as `exceptions_app`: a page
# of the site's layout for a browser, the answer `ActionDispatch::PublicExceptions`
# gives to anything else. `ActionDispatch::ShowExceptions` has already turned
# the request into a `GET` of `/<status>`.
module ErrorPages
  STATUSES = [400, 404, 422, 500].freeze
  FALLBACK = Rails.public_path.join('500.html')

  # Read again by Rails for the page, the query string and the body of a
  # request refused for being unreadable would raise once more.
  READ_FROM_THE_REQUEST = %w[QUERY_STRING CONTENT_TYPE CONTENT_LENGTH rack.input].freeze

  def self.call(env)
    request = ActionDispatch::Request.new(env)
    return ActionDispatch::PublicExceptions.new(Rails.public_path).call(env) unless page?(request)

    render_page(env)
  end

  # `PublicExceptions` renders a file for whatever it cannot serialise its body
  # to, JSON and XML being what it can.
  def self.page?(request)
    format = request.formats.first
    STATUSES.include?(request.path_info.delete_prefix('/').to_i) &&
      (format.nil? || !{}.respond_to?("to_#{format.to_sym}"))
  end

  def self.render_page(env)
    bare = env.except(*READ_FROM_THE_REQUEST).reject { |key, _| key.start_with?('action_dispatch.request.') }
    ErrorPagesController.action(:show).call(bare.merge('rack.input' => StringIO.new))
  rescue StandardError => e
    Rails.logger.error(LogLine.t('middleware.error_pages.not_rendered', error: "#{e.class}: #{e.message}"))
    [500, { 'content-type' => 'text/html; charset=utf-8' }, [FALLBACK.read]]
  end

  private_class_method :page?, :render_page
end
