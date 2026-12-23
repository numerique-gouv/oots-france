module ReadsFrenchDeclaration
  extend ActiveSupport::Concern

  included do
    helper_method :editable?, :submission_status
  end

  private

  def country = ::Declaration::COUNTRY

  def editable? = named_administrator?

  def submission_status = @submission_status ||= LcmSubmissionStatus.latest

  def reread? = params[:relue].present?

  def evidence_broker
    @evidence_broker ||= EvidenceBrokerClient.new(query: CommonServicesQuery.new(CommonServicesInstance::EVIDENCE_BROKER, fresh: reread?))
  end
end
