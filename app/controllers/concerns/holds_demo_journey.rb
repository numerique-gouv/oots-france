# What `Demo::CompleteIdentification` refused to hold, these pages refuse to show. A session
# written under an earlier shape would otherwise render as a form with blank rows, or seal a
# beneficiary token naming nobody — neither of which any layer below would notice.
module HoldsDemoJourney
  extend ActiveSupport::Concern
  include ReadsDemoJourney

  included do
    before_action :require_journey
    helper_method :demo_specification
  end

  private

  def demo_specification = journey.specification

  def request_card(requirement_uuid:, requirement_id:, added:)
    DemoRequestCard.new(requirement_uuid:, requirement_id:, added:,
      exchanges: ::Demo::Request.exchanges(journey_id: journey.id, requirement_uuid:))
  end

  def require_journey
    redirect_to demo_path(:root) unless journey_held? && walked_line?
  end
end
