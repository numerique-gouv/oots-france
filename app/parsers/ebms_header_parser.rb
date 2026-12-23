class EbmsHeaderParser
  include OotsNamespaces

  def initialize(document)
    @user_message = at(document, '//eb:Messaging/eb:UserMessage')
    raise UnreadableMessageError, I18n.t('parsers.ebms_header.no_header') if @user_message.nil?
  end

  def action = text_at(user_message, './eb:CollaborationInfo/eb:Action')

  def service = text_at(user_message, './eb:CollaborationInfo/eb:Service')&.strip

  # `R-EDM-ebMS-017` and `-037` compare through `normalize-space()`, where `-038`
  # compares the raw value. Read otherwise, this side refuses a conformant request
  # from a gateway that indents its header, and a correspondent indenting its
  # request and not its response names two exchanges (chapter 4.4).
  def conversation_id = normalised(text_at(user_message, './eb:CollaborationInfo/eb:ConversationId'))

  def exchange_id = normalised(property('ExchangeId'))

  # R-EDM-ebMS-019 requires the property, R-EDM-ebMS-038 fixes its value. It is
  # the same version the body declares in its `SpecificationIdentifier` slot, and
  # the two must agree.
  def specification_id = property('SpecificationId')

  # C1 and C4, value and `type`, which every answer copies back swapped — chapter
  # 4.7 §2.4, `R-ebMS_ebMS-05` to `-08`. Read raw: those rules compare the
  # strings without `normalize-space()`.
  def original_sender = identity('originalSender')

  def final_recipient = identity('finalRecipient')

  # The instant the sending gateway stamped, the only origin a timeout of chapter
  # 4.4 can be counted from: `retention_undownloaded` lets the gateway hold a
  # message for two and a half days, which the periodic sweep then brings back as
  # if it were new.
  def sent_at
    stamped = text_at(user_message, './eb:MessageInfo/eb:Timestamp')
    Time.zone.iso8601(stamped.to_s)
  rescue ArgumentError
    raise UnreadableMessageError, I18n.t('parsers.ebms_header.timestamp_unreadable', value: stamped)
  end

  # Read as an access point rather than a bare string: a response without a
  # recipient goes nowhere, and the failure must show here.
  def sender
    party = at(user_message, './eb:PartyInfo/eb:From/eb:PartyId')
    raise UnreadableMessageError, I18n.t('parsers.ebms_header.no_sender') if party.nil?

    AccessPoint.new(id: party.text, type_id: attribute(party, 'type'))
      .validate!(:message_sender, error: UnreadableMessageError)
  end

  # Not refused as `sender` is: chapter 3.6.3 §3.6 writes the LCM access point
  # under `unregistered` in the `eb:From` of a response and under
  # `unregistered:oots` in the `eb:To` of a request.
  def sender_party_id = normalised(text_at(user_message, './eb:PartyInfo/eb:From/eb:PartyId'))

  # In the order the header declares them: chapter 4.8 asks the log for « full
  # content of first MIME part ». `R-EDM-ebMS-032` asks for the RegRep document
  # first in a response at warning severity only, so reading by type would hide a
  # correspondent putting something else there.
  def payload_parts
    all(user_message, './eb:PayloadInfo/eb:PartInfo').map do |part|
      { mime_type: part_property(part, 'MimeType'), href: attribute(part, 'href') }
    end
  end

  private

  attr_reader :user_message

  # `normalize-space()` also collapses inner runs, but inner whitespace fails the
  # UUID pattern whether it is collapsed or not.
  def normalised(value) = value&.strip

  def property(name) = text_at(user_message, property_path(name))

  def identity(name)
    found = at(user_message, property_path(name))
    EbmsIdentity.new(id: found&.text, type_id: attribute(found, 'type'))
  end

  def property_path(name) = "./eb:MessageProperties/eb:Property[@name='#{name}']"

  def part_property(part, name) = text_at(part, "./eb:PartProperties/eb:Property[@name='#{name}']")
end
