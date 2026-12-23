class AnswerPreviewedRequestJob < ApplicationJob
  queue_as :default

  def perform(preview_session_id)
    EvidenceProvision::AnswerAfterPreview.call(preview_session_id:)
  end
end
