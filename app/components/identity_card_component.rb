# No attribute is offered as a field: on the demonstration procedure, chapter
# 2.2 §2 makes the portal answerable for the identity in the request matching
# the one the eID means yielded.
class IdentityCardComponent < ViewComponent::Base
  def initialize(identity:, labels: {}, full_width: false)
    @identity = identity
    @wording = IdentityWording.new(identity)
    @labels = labels
    @full_width = full_width
    super()
  end

  def width_classes = @full_width ? 'fr-col-12' : 'fr-col-12 fr-col-md-8'

  def civil
    filled(
      family_name: identity.family_name,
      given_name: identity.given_name,
      birthdate: identity.birthdate,
      place_of_birth: wording.place_of_birth,
      gender: wording.gender,
    )
  end

  # A badge rather than a row: chapter 2.1 §2.1 has the level of assurance of
  # the eID means « included in the evidence request », and §1 has each evidence
  # type registered in the Data Service Directory carry the level it asks for.
  def level = identity.level_of_assurance.presence

  def level_label = t('components.identity_card.attributes.level_of_assurance')

  def eidas_identifier
    value = identity.eidas_identifier.presence
    t('components.identity_card.eidas_identifier_html', value:) if value
  end

  private

  attr_reader :identity, :wording, :labels

  def filled(attributes)
    attributes.filter_map do |name, value|
      [labels.fetch(name) { t("components.identity_card.attributes.#{name}") }, value] if value.present?
    end
  end
end
