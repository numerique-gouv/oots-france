# Each block follows its own request — chapter 4.4 §4.2.2 has « different
# basic flows … executed sequentially and/or in parallel », and a combination is
# satisfied only once each of its types is (chapter 3.2.2 §2.3).
class CardRequestZoneComponent < ViewComponent::Base
  Type = Data.define(:uuid, :name, :language)

  def initialize(requirement_uuid:, blocks:)
    @requirement_uuid = requirement_uuid
    @blocks = blocks
    super()
  end

  attr_reader :blocks

  # Chapter 3.2.2 §2.3 has the list « satisfied, if and only if, for all
  # included Evidence Types in this List, corresponding conformant Evidence(s)
  # are provided ».
  def complete? = blocks.many? && blocks.all?(&:delivered?)

  def polling? = blocks.any?(&:polling?)

  # The controller compares it with what is on screen, and a waiting that goes
  # on is not replaced. A queued block counts, so that the document before it
  # arriving is a change.
  def outcome = blocks.map(&:state).join(' ')
end
