class EventTypeComponent < ViewComponent::Base
  BADGES = {
    'request_sent' => :info,
    'request_received' => :info,
    'response_sent' => :success,
    'response_received' => :success,
    'evidence_delivered' => :success,
    'evidence_erased' => :warning,
    'error_sent' => :warning,
    'error_received' => :warning,
    'request_refused' => :error,
    'response_refused' => :error,
    'message_unreadable' => :error,
    'message_unhandled' => :error,
    'answer_not_sent' => :error,
    'answer_outcome_unknown' => :warning,
    'preview_visited' => :info,
    'preview_identified' => :info,
    'preview_decided' => :info,
    'return_to_procedure' => :info,
  }.freeze

  def initialize(event_type:)
    @event_type = event_type
    super()
  end

  def call
    render(DsfrComponent::BadgeComponent.new(status: BADGES.fetch(@event_type, :info), size: :sm)) do
      t("admin.journal.event_types.#{@event_type}", default: @event_type)
    end
  end
end
