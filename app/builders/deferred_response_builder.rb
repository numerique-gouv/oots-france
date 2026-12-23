# `R-EDM-RESP-S006` allows two statuses and this builder always writes the
# second; `R-EDM-RESP-S045` then requires the date by which the evidence will be
# available, and `R-EDM-RESP-S007` the `RegistryObjectList`, which chapter 4.5.2
# leaves empty for want of anything available.
class DeferredResponseBuilder < ApplicationBuilder
  # France defers no real document, so the announced date is an offset from the
  # answer rather than an availability anyone computed. Stub, tracked as
  # OOTS-91.
  DEFERRAL = 1.day

  attr_reader :request_id, :provider, :available_at, :document_id

  def initialize(
    requester:, request_id:, provider:,
    specification: EdmSpecification.preferred, clock: Clock.new, uuid: UuidGenerator.new
  )
    @specification = specification
    @requester = requester
    @provider = provider
    @request_id = request_id
    @instant = clock.now
    @available_at = @instant.getutc + DEFERRAL
    @document_id = uuid.next
  end

  protected

  def template_name = 'deferred_response.xml.erb'

  private

  def provider_agent
    AgentBuilder.new(
      identity: provider.ebms_identity.validate!(:provider),
      names: provider.descriptions,
      address: provider.address,
      classification: EvidenceProvider::PROVIDER,
    ).render
  end

  def requester_agent
    AgentBuilder.new(
      identity: @requester.ebms_identity.validate!(:requester),
      names: { @requester.language => @requester.name },
    ).render
  end
end
