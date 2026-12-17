# What the Lifecycle Management interface answers a submission with, chapter
# 3.6.3 §3.3 and §3.4, delivered in the envelope the gateway hands an incoming
# message over in: the captured one, its service, its action and its body
# replaced. No LCM answer has been captured yet.
module LcmResponses
  REGISTRY_RESPONSE = 'xmlns:rs="urn:oasis:names:tc:ebxml-regrep:xsd:rs:4.0" ' \
                      'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"'.freeze

  def lcm_success(request_id)
    %(<rs:RegistryResponse #{REGISTRY_RESPONSE} requestId="#{request_id}" status="urn:oasis:names:tc:ebxml-regrep:ResponseStatusType:Success"/>)
  end

  def lcm_failure(request_id = nil, type: 'rs:InvalidRequestExceptionType', code: 'LCM:ERR:0001', detail: nil)
    named = request_id && %( requestId="#{request_id}")
    detailed = detail && %( detail="#{detail}")

    %(<rs:RegistryResponse #{REGISTRY_RESPONSE}#{named} status="urn:oasis:names:tc:ebxml-regrep:ResponseStatusType:Failure">) +
      %(<rs:Exception xsi:type="#{type}" severity="urn:oasis:names:tc:ebxml-regrep:ErrorSeverityType:Error" ) +
      %(message="Soumission refusée" code="#{code}"#{detailed}/></rs:RegistryResponse>)
  end

  def lcm_envelope(body, **) = RetrievedMessageParser.new(lcm_retrieved_message(body, **))

  # What `retrieveMessage` answers, as the gateway writes it.
  def lcm_retrieved_message(body, action: 'SubmitObjectsResponse', service: 'LifecycleManager')
    document = Nokogiri::XML(real_envelope('objectNotFoundError'))
    namespaces = OotsNamespaces::NAMESPACES
    document.at_xpath('//eb:Service', namespaces).content = service
    document.at_xpath('//eb:Action', namespaces).content = action
    document.at_xpath('//payload/value').content = Base64.strict_encode64(body)

    document.to_xml
  end
end
