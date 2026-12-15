require 'json_schemer'

# Holds every answer a request spec gets from a route `docs/openapi.yml`
# describes to that description: its status must be described under the
# operation, and its body must validate against the schema given there. The
# description being the one description of the contract, an answer that drifts
# from it fails the suite, naming what drifted.
#
# A request carrying a parameter only the demonstration procedure sends, which
# the description leaves out, is outside the described contract, and its answer
# is not judged. A request carrying any other field the operation does not
# describe is judged all the same: a field renamed on one side never switches
# the check off.
module ContractConformance
  module_function

  DEMONSTRATION_FIELDS = %w[specification requirementOutsideProcedure].freeze

  def check!(request, response)
    operation, pointer = operation_for(request)
    return if operation.nil? || outside_contract?(request, operation)

    label = "#{request.request_method} #{request.path}"
    status_pointer = described_status(operation, pointer, response.status)
    fail_with("#{label} : le statut #{response.status} n'est pas décrit dans docs/openapi.yml") if status_pointer.nil?

    errors = body_errors(status_pointer, response)
    fail_with("#{label} → #{response.status} s'écarte de docs/openapi.yml :\n  #{errors.join("\n  ")}") if errors.any?
  end

  def fail_with(message) = RSpec::Expectations.fail_with(message)

  def document = ContractDescription.document

  def schemer = @schemer ||= JSONSchemer.openapi(document)

  # Each described path as a pattern, its parameters matching one segment.
  def paths
    @paths ||= document.fetch('paths').keys.index_with { |template| /\A#{template.gsub(/\{[^}]+\}/, '[^/]+')}\z/ }
  end

  def operation_for(request)
    template, = paths.find { |_, pattern| pattern.match?(request.path) }
    return if template.nil?

    verb = request.request_method.downcase
    operation = document.dig('paths', template, verb)
    [operation, "#/paths/#{escape(template)}/#{verb}"] if operation
  end

  def outside_contract?(request, operation)
    undescribed_fields(request, operation).intersect?(DEMONSTRATION_FIELDS)
  end

  def undescribed_fields(request, operation) = sent_fields(request).uniq - described_fields(operation)

  # Read from the raw query string, which Rails may refuse to parse.
  def sent_fields(request)
    query = request.query_string.split('&').map { |pair| CGI.unescape(pair.split('=', 2).first.to_s).sub(/\[.*/m, '') }
    body_fields(request) + query.reject(&:empty?)
  end

  def body_fields(request)
    body = JSON.parse(request.raw_post.to_s) if request.content_mime_type&.json?
    body.is_a?(Hash) ? body.keys : []
  rescue JSON::ParserError
    []
  end

  def described_fields(operation)
    parameters = operation.fetch('parameters', []).map { |parameter| resolve(parameter)['name'] }
    schema = operation.dig('requestBody', 'content', 'application/json', 'schema')
    parameters + (schema ? resolve(schema).fetch('properties', {}).keys : [])
  end

  # The response object the status falls under — exact, then its range, then
  # `default` —, as the pointer of where it is written, `$ref` followed.
  def described_status(operation, pointer, status)
    key = [status.to_s, "#{status / 100}XX", 'default'].find { |candidate| operation['responses'].key?(candidate) }
    return if key.nil?

    described = operation.dig('responses', key)
    described.key?('$ref') ? described['$ref'] : "#{pointer}/responses/#{key}"
  end

  def body_errors(status_pointer, response)
    content = resolve('$ref' => status_pointer).fetch('content', {})
    return media_type_errors(content, response) if content.any? && content.keys.exclude?(response.media_type)
    return [] if content.dig('application/json', 'schema').nil?

    schema_errors("#{status_pointer}/content/application~1json/schema", response.body)
  end

  def media_type_errors(content, response) = ["le type #{response.media_type} n'est pas décrit : #{content.keys.join(', ')}"]

  def schema_errors(pointer, body)
    schemer.ref(pointer).validate(JSON.parse(body)).map { |error| error.fetch('error') }
  rescue JSON::ParserError => e
    ["le corps n'est pas du JSON : #{e.message}"]
  end

  def resolve(node)
    return node unless node.is_a?(Hash) && node.key?('$ref')

    tokens = node['$ref'].delete_prefix('#/').split('/')
    document.dig(*tokens.map { |token| URI.decode_uri_component(token).gsub('~1', '/').gsub('~0', '~') })
  end

  # RFC 6901 §6: a pointer in a URI fragment is percent-encoded besides.
  def escape(token) = URI.encode_uri_component(token.gsub('~', '~0').gsub('/', '~1'))

  module Session
    def process(...)
      super.tap { ContractConformance.check!(request, response) }
    end
  end
end

ActionDispatch::Integration::Session.prepend(ContractConformance::Session)
