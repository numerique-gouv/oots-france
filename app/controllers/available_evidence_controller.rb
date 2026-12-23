# Read from a copy of the directories and never from them: chapter 3.7 §4, « Clients should limit
# unnecessary access ».
class AvailableEvidenceController < ApplicationController
  include ChosenLanguage
  include RecognisesAdministrator

  helper_method :snapshot, :last_failure, :country_names

  def index
    return unless snapshot

    @requirements = federation.requirements.reject(&:smoke_test?)
      .sort_by { |requirement| sort_key(requirement.display_name) }
    @publishing = federation.publishing(@requirements)
    @country_choices = country_choices
  end

  def show
    raise ActiveRecord::RecordNotFound if snapshot.nil?

    requirement = shown_requirement
    raise ActiveRecord::RecordNotFound if requirement.nil? || requirement.smoke_test?

    @availability = RequirementAvailability.new(snapshot:, federation:, requirement:, country_names:)
  end

  private

  def snapshot = @snapshot ||= DirectorySnapshot.current

  def country_names = @country_names ||= CodeListClient.new.country_names(lang: I18n.locale)

  def last_failure = (DirectorySnapshot.last_failure if named_administrator?)

  def federation
    @federation ||= Directories::Federation.new(
      evidence_broker: EvidenceBrokerClient.new(query: Directories::RecordedQuery.new(snapshot)),
      own_instances: Directories::RecordedInstances.new(snapshot),
    )
  end

  # Looked up among the requirements read rather than through `Federation#requirement`, which
  # answers an unknown one by the error of an instance that could not be read.
  def shown_requirement = federation.requirements.find { |found| found.uuid == params[:requirement_id] }

  def presentation_page? = true

  def country_choices
    @publishing.values.flatten.uniq.sort_by { |code| sort_key(country_names[code] || code) }
      .map { |code| [CountryTagComponent.label(code, country_names[code]), code] }
  end

  def sort_key(name) = ActiveSupport::Inflector.transliterate(name.to_s).downcase
end
