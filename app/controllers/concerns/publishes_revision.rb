# A job applies the form's `wording` to what the directories publish (chapter 3.6.3 §3.1).
module PublishesRevision
  private

  def publish(template, target:)
    return render(template, status: :unprocessable_content) unless @form.valid?

    outcome = open_publication(target)
    return refuse(template, :"interactors.failures.#{outcome.error[:key]}", outcome.error[:errors]) if outcome.failure?

    submission = outcome.submission
    PublicationDraft.keep(submission, path: yield(submission), attributes: @form.attributes)
    redirect_to admin_declaration_submission_path(submission), status: :see_other
  end

  def open_publication(target) = DeclarationSubmitting::OpenPublication.call(origin:, wording: @form.wording, target:)

  def refuse(template, title, details)
    flash.now[:alert] = title
    flash.now[:details] = details
    render template, status: :unprocessable_content
  end

  def drafted_attributes
    submission = params[:brouillon].presence && LcmSubmission.find_by(id: params[:brouillon], origin:)
    draft = submission && PublicationDraft.find(submission)
    draft&.attributes&.symbolize_keys
  end
end
