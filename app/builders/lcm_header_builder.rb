# The ebMS header of a submission to the Lifecycle Management interface,
# chapter 3.6.3 §3.6: the service `LifecycleManager`, the action
# `SubmitObjectsRequest`, France's access point as `eb:From`, the Common
# Services LCM access point as `eb:To` and `finalRecipient`, and the competent
# authority as `originalSender`.
#
# Unlike `EbmsHeaderBuilder`, it carries no `ExchangeId` nor `SpecificationId`
# property: §3.6 names neither and refers the rest to chapter 4.7.3, whose
# two properties are those of an EDM exchange, and the gateway refuses a
# property the LCM leg of the PMode does not declare (`EBMS:0010`). The conversation is the request's
# `id`, the one value that names the submission.
class LcmHeaderBuilder < ApplicationBuilder
  SERVICE = 'LifecycleManager'.freeze
  ACTION = 'SubmitObjectsRequest'.freeze

  # « urn:oasis:names:tc:ebcore:partyid-type:unregistered:oots », §3.6, for
  # both `eb:To` and `finalRecipient`.
  COMMON_SERVICES_PARTY_TYPE = "#{IdentifierScheme::UNREGISTERED_PREFIX}oots".freeze

  attr_reader :sender, :recipient, :original_sender, :payload_id, :conversation_id, :message_id

  def initialize(payload_id:, conversation_id:, sender: AccessPoint.sender,
                 recipient: Settings.lcm_party, original_sender: Settings.lcm_authority,
                 clock: Clock.new, uuid: UuidGenerator.new)
    @sender = sender
    @recipient = EbmsIdentity.new(id: recipient, type_id: COMMON_SERVICES_PARTY_TYPE).validate!(:final_recipient)
    @original_sender = EbmsIdentity.new(**original_sender).validate!(:original_sender)
    @payload_id = payload_id
    @conversation_id = conversation_id
    @instant = clock.now
    @message_id = "#{uuid.next}@#{EbmsHeaderBuilder::IDENTIFIER_SUFFIX}"
  end

  protected

  def template_name = 'lcm_header.xml.erb'
end
