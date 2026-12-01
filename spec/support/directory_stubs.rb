# Answers the central directories with what they really answered, captured on
# the acceptance environment.
#
# Only the DNS is doubled. The signature of each answer is verified for real,
# against the trust store the deployment carries, so a spec built on this
# exercises the whole HTTP boundary — version header, refusal codes, signature
# — and not a shape someone wrote down.
module DirectoryStubs
  ACCEPTANCE = 'https://query.cs.acc.oots.tech.ec.europa.eu'.freeze

  # Italy's own instance in acceptance, which `it.eb.v1.cs.acc.*` designates.
  ITALY = 'https://pre.servizisdg.gov.it'.freeze

  # The instance itself stays real, so the certificates an answer is verified
  # against are those the country of the query declares.
  #
  # `own` makes a country's record resolve to an instance of its own, by its
  # address, or fail with the error given — or with the one a block raises,
  # when it must be built where the resolution runs.
  def stub_directory_resolution(own: {})
    allow(CommonServicesInstance).to receive(:new).and_wrap_original do |original, service, **options|
      original.call(service, **options).tap do |instance|
        resolved = own.fetch(options[:country].to_s.upcase, ACCEPTANCE)
        allow(instance).to receive(:base_url) { resolved_address(resolved, service) }
      end
    end
  end

  def resolved_address(resolved, service)
    raise resolved if resolved.is_a?(Exception)

    resolved.respond_to?(:call) ? resolved.call : "#{resolved}/#{service}/"
  end

  # The two Evidence Broker queries share an address and are told apart by
  # their `queryId`. `requirement:` narrows the second one further: a procedure
  # resting on several requirements is asked about each of them separately, and
  # a double answering all of them alike cannot tell which was asked for.
  # `country:` narrows on the `country-code` in the same way: a card resolved in
  # another member state is answered what that one publishes. `evidence_type:`
  # narrows the Data Service Directory query on its `evidence-type-classification`:
  # a country publishing several types is answered for each separately.
  def stub_directory(service, query_fragment, fixture, requirement: nil, country: nil, evidence_type: nil)
    body, headers = common_services_answer(fixture)

    stub_directory_body(service, query_fragment, body, headers, requirement:, country:, evidence_type:)
  end

  def stub_directory_body(service, query_fragment, body, headers = { 'content-type' => 'application/x-ebrs+xml' },
                          requirement: nil, country: nil, evidence_type: nil, base: ACCEPTANCE)
    asked = { 'queryId' => a_string_including(query_fragment) }
    asked['requirement-id'] = requirement if requirement
    asked['country-code'] = country if country
    asked['evidence-type-classification'] = evidence_type if evidence_type

    stub_request(:get, "#{base}/#{service}/rest/search")
      .with(query: hash_including(asked))
      .to_return(body:, headers:)
  end

  # The one directory answer the home page of the demonstration reads, which
  # every spec landing there needs whatever it came to prove. `T1` and not `00`:
  # the page stands under the title France declared its own procedure with, and
  # only the `T1` capture carries one.
  def stub_demonstration_requirements
    stub_directory_resolution
    stub_directory('eb', 'requirements-by-procedure', 'eb_requirements_t1_fr')
  end

  # A body altered to make a case the captured answers do not hold no longer
  # matches the signature that came with it, and that check is what would fail
  # first. Doubling it is the only way to serve a hand-made answer through the
  # whole client.
  def stub_directory_signature
    allow(CommonServicesSignature).to receive(:new)
      .and_return(instance_double(CommonServicesSignature, verify!: true))
  end
end
