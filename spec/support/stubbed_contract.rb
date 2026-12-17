# The requester contract the request card and the demonstration call inside
# the process, answered first by whatever `stub_request` an example declared
# for its address — the doubles of `DemoContractStubs` and `CardContractStubs`
# — and by the router otherwise. Each call is put in WebMock's registry, so that
# `a_request(...)`, `have_been_made` and `contract_demands` see it as they see a
# request that left over HTTP.
class StubbedContract
  def call(env)
    signature = signature_of(env)
    WebMock::RequestRegistry.instance.requested_signatures.put(signature)
    answer = WebMock::StubRegistry.instance.response_for_request(signature)
    return Rails.application.routes.call(env) unless answer

    answered(answer)
  end

  private

  def signature_of(env)
    request = Rack::Request.new(env)
    body = request.body&.read.to_s
    request.body&.rewind

    WebMock::RequestSignature.new(request.request_method.downcase.to_sym, request.url, body:,
      headers: { 'Authorization' => env['HTTP_AUTHORIZATION'], 'Content-Type' => env['CONTENT_TYPE'] }.compact)
  end

  def answered(answer)
    answer.raise_error_if_any
    raise Timeout::Error, 'execution expired' if answer.should_timeout

    [answer.status.first, answer.headers || {}, [answer.body.to_s]]
  end
end

RequesterContract.target = StubbedContract.new
