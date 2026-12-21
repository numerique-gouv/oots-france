# The ebMS header of a message the gateway handed us.
class EbmsHeaderParser
  include OotsNamespaces

  def initialize(document)
    @user_message = at(document, '//eb:Messaging/eb:UserMessage')
    raise UnreadableMessageError, I18n.t('parsers.ebms_header.no_header') if @user_message.nil?
  end

  def action = text_at(user_message, './eb:CollaborationInfo/eb:Action')

  def service = text_at(user_message, './eb:CollaborationInfo/eb:Service')&.strip

  # `R-EDM-ebMS-017` and `-037` both compare what they constrain through
  # `normalize-space()`, where `-038` next door compares the raw string value:
  # for these two identifiers, and for them alone, surrounding whitespace is not
  # part of the value, and a correspondent whose gateway indents its header
  # sends one the rules accept. Read the same way here, or this side refuses a
  # conformant request — and loses the correlation chapter 4.4 builds on
  # `ExchangeId`, a correspondent indenting its request and not its response
  # otherwise naming two different exchanges.
  def conversation_id = normalised(text_at(user_message, './eb:CollaborationInfo/eb:ConversationId'))

  def exchange_id = normalised(property('ExchangeId'))

  # R-EDM-ebMS-019 requires the property, R-EDM-ebMS-038 fixes its value. It is
  # the same version the body declares in its `SpecificationIdentifier` slot,
  # and the two must agree — see `EdmSpecification`.
  def specification_id = property('SpecificationId')

  # C1 and C4 as the sender's header names them, value and `type`, which every
  # answer copies back swapped — chapter 4.7 §2.4, `R-ebMS_ebMS-05` to `-08`.
  # Read raw: those rules compare the strings without `normalize-space()`, so a
  # value trimmed here would no longer be the one they hold the answer to.
  def original_sender = identity('originalSender')

  def final_recipient = identity('finalRecipient')

  # The instant the sending gateway stamped, and the only origin a timeout of
  # chapter 4.4 can be counted from: our own reception says when we took the
  # message in hand, not when it arrived — `retention_undownloaded` lets the
  # gateway hold one for two and a half days, which the periodic sweep then
  # brings back as if it were new.
  def sent_at
    stamped = text_at(user_message, './eb:MessageInfo/eb:Timestamp')
    Time.zone.iso8601(stamped.to_s)
  rescue ArgumentError
    raise UnreadableMessageError, I18n.t('parsers.ebms_header.timestamp_unreadable', value: stamped)
  end

  # Where the message came from, and therefore where our answer goes. Read as an
  # access point rather than a bare string: a response without a recipient goes
  # nowhere, and the failure must show here.
  def sender
    party = at(user_message, './eb:PartyInfo/eb:From/eb:PartyId')
    raise UnreadableMessageError, I18n.t('parsers.ebms_header.no_sender') if party.nil?

    AccessPoint.new(id: party.text, type_id: attribute(party, 'type'))
      .validate!(:message_sender, error: UnreadableMessageError)
  end

  # Not refused as `sender` is: chapter 3.6.3 §3.6 writes the LCM access point
  # under `unregistered` in the `eb:From` of a response and under
  # `unregistered:oots` in the `eb:To` of a request, so only the value is read.
  def sender_party_id = normalised(text_at(user_message, './eb:PartyInfo/eb:From/eb:PartyId'))

  # The parts in the order the header declares them, which is what chapter 4.8
  # asks the log for: « full content of first MIME part », the first one and not
  # the one whose type happens to suit.
  #
  # A request and an exception leave no room for doubt — `R-EDM-ebMS-023` allows
  # them one part and `R-EDM-ebMS-030` fixes its type, both fatal. A response is
  # weaker: `R-EDM-ebMS-032` asks for the RegRep document first, but only at
  # warning severity, so a correspondent can put something else there and still
  # break no fatal rule. Reading by position and recording what was declared is
  # what makes that gap visible; reading by type would hide it.
  def payload_parts
    all(user_message, './eb:PayloadInfo/eb:PartInfo').map do |part|
      { mime_type: part_property(part, 'MimeType'), href: attribute(part, 'href') }
    end
  end

  private

  attr_reader :user_message

  # What `normalize-space()` does that matters here. It also collapses inner
  # runs, which no value either rule could accept would survive anyway: inner
  # whitespace fails the UUID pattern whether it is collapsed or not.
  def normalised(value) = value&.strip

  def property(name) = text_at(user_message, property_path(name))

  def identity(name)
    found = at(user_message, property_path(name))
    EbmsIdentity.new(id: found&.text, type_id: attribute(found, 'type'))
  end

  def property_path(name) = "./eb:MessageProperties/eb:Property[@name='#{name}']"

  def part_property(part, name) = text_at(part, "./eb:PartProperties/eb:Property[@name='#{name}']")
end
