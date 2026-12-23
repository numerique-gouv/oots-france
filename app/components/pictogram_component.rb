# Always decorative. Every pictogram placed here stands beside the wording that
# names what it depicts — an identity, a document — so an alternative would have
# a screen reader say the same thing twice (RGAA 1.2).
class PictogramComponent < ViewComponent::Base
  DIRECTORY = 'artwork/pictograms'.freeze

  def initialize(name:)
    @name = name
    super()
  end

  def source = image_path("#{DIRECTORY}/#{@name}.svg")
end
