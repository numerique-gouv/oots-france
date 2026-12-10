module Admin
  module Declaration
    # Where the submission of the evidence type the form saved stands while it
    # prepares or waits for its answer, and whence the outcome sends the
    # administrator on: back to the form on a refusal, to the list of
    # requirements, read again past the cache, otherwise. Leaving it stops
    # nothing. Chapter 3.6.3 promises no delay; the deployment's deadline
    # bounds the wait.
    class SubmissionsController < Admin::BaseController
      before_action :require_named_administrator

      # What the page refreshes after; the worker settles the submission as the
      # answer arrives.
      REFRESH = 5

      def show
        submission = LcmSubmission.find(params.expect(:id))
        @status = LcmSubmissionStatus.new(submission)
        return if @status.waiting?

        redirect_to destination(submission), flash: { submission: submission.id }
      end

      private

      def destination(submission)
        draft = EvidenceTypeDraft.find(submission)
        return draft.path if @status.refused? && draft

        admin_declaration_requirements_path(relue: 1)
      end
    end
  end
end
