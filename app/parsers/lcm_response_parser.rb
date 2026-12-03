# The `rs:RegistryResponse` the Lifecycle Management interface answers a
# submission with: chapter 3.6.3 §3.3 on success, §3.4 on failure, where the
# `requestId` may be missing (`R-LCM-ERR-003`, under `LCM:ERR:0003` only).
class LcmResponseParser
  include OotsNamespaces

  SUCCESS = 'urn:oasis:names:tc:ebxml-regrep:ResponseStatusType:Success'.freeze
  FAILURE = 'urn:oasis:names:tc:ebxml-regrep:ResponseStatusType:Failure'.freeze

  def initialize(document)
    @response = at(document, '/rs:RegistryResponse')
    raise UnreadableMessageError, I18n.t('parsers.lcm_response.not_a_registry_response') if @response.nil?
  end

  def request_id = attribute(response, 'requestId').presence

  def status = attribute(response, 'status')

  def success? = status == SUCCESS

  def failure? = status == FAILURE

  # Each `rs:Exception` as received, its `xsi:type` reduced to its local name:
  # `AuthorizationException`, which §3.6 asks for and `LCMErrorCodes` does not
  # carry, is told apart by it alone.
  def exceptions
    all(response, './rs:Exception').map do |exception|
      {
        'type' => attribute(exception, 'type', 'xsi').to_s.split(':').last,
        'code' => attribute(exception, 'code'),
        'message' => attribute(exception, 'message'),
        'severity' => attribute(exception, 'severity'),
        'detail' => attribute(exception, 'detail'),
      }.compact
    end
  end

  private

  attr_reader :response
end
