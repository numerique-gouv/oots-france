# The values are shown as their source wrote them: rewriting them would be
# asserting an identity nobody attested.
class IdentityWording
  def initialize(identity)
    @identity = identity
  end

  def gender
    return nil if identity.gender.blank?

    I18n.t("presenters.identity.genders.#{identity.gender}")
  end

  def place_of_birth = identity.place_of_birth.presence

  private

  attr_reader :identity
end
