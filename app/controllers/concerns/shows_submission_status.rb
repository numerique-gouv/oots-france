# Where the submission the waiting page sent the administrator on from stands,
# read again on arrival: the redirect carries its identifier alone, what the
# Lifecycle Management interface answered being too long for a flash, which
# travels in the session cookie.
module ShowsSubmissionStatus
  extend ActiveSupport::Concern

  included do
    helper_method :arrived_status
  end

  private

  def arrived_status
    return @arrived_status if defined?(@arrived_status)

    submission = flash[:submission].presence && LcmSubmission.find_by(id: flash[:submission])
    @arrived_status = submission && LcmSubmissionStatus.new(submission)
  end
end
