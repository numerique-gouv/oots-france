module Admin
  module Declaration
    # Chapter 3.6.3 promises no delay for the answer; the deployment's deadline bounds the wait.
    class SubmissionsController < Admin::BaseController
      before_action :require_named_administrator

      REFRESH = 5

      def show
        submission = LcmSubmission.find(params.expect(:id))
        @status = LcmSubmissionStatus.new(submission)
        return if @status.waiting?

        redirect_to destination(submission), flash: { submission: submission.id }
      end

      private

      def destination(submission)
        draft = PublicationDraft.find(submission)
        return draft.path if @status.refused? && draft

        submission.procedure? ? admin_declaration_procedures_path(relue: 1) : admin_declaration_requirements_path(relue: 1)
      end
    end
  end
end
