class EbmsHeaderBuilder < ApplicationBuilder
  SERVICE = 'QueryManager'.freeze
  SERVICE_TYPE = 'urn:oasis:names:tc:ebcore:ebrs:ebms:binding:1.0'.freeze
  REGREP_MIME_TYPE = 'application/x-ebrs+xml'.freeze
  # The right-hand side of the RFC 2822 form `eb:MessageId` and the payload's
  # `cid:` take; no chapter fixes the domain.
  IDENTIFIER_SUFFIX = 'oots.eu'.freeze

  attr_reader :action, :recipient, :sender, :original_sender, :final_recipient,
    :payload_id, :conversation_id, :attachment, :message_id, :exchange_id

  def initialize(
    action:, recipient:, original_sender:, final_recipient:, payload_id:,
    conversation_id:, exchange_id:, attachment: EmptyAttachment.new,
    sender: AccessPoint.sender, specification: EdmSpecification.preferred, clock: Clock.new, uuid: UuidGenerator.new
  )
    @action = action
    @specification = specification
    # An access point with no identity travels to the gateway as a property it
    # accepts and routes nowhere, which shows up only as silence on the other
    # side.
    @recipient = recipient.validate!(:recipient_access_point)
    @sender = sender
    @original_sender = original_sender.validate!(:original_sender)
    @final_recipient = final_recipient.validate!(:final_recipient)
    @payload_id = payload_id
    @conversation_id = conversation_id
    @attachment = attachment
    @instant = clock.now
    @message_id = "#{uuid.next}@#{IDENTIFIER_SUFFIX}"
    # Required whatever the version, and never minted here. Chapter 4.4 has
    # every message of one exchange reuse its `ExchangeId` — a value drawn at
    # serialisation time would be a new one per message, which is the
    # correlation the preview depends on, lost. In 1.2 it names the exchange
    # here and travels nowhere: `R-EDM-ebMS-037` is a rule of 2.0.1 alone, and
    # `R-EDM-ebMS-018` counts two properties where 2.0.1 counts four.
    @exchange_id = exchange_id
  end

  protected

  def template_name = 'ebms_header.xml.erb'
end
