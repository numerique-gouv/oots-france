class CountryTagListComponent < ViewComponent::Base
  def initialize(codes:, names: {}, link: nil, caption: nil)
    @codes = codes.compact_blank.uniq.sort
    @names = names
    @link = link
    @caption = caption
    super()
  end

  attr_reader :caption

  def render? = @codes.any?

  def entries
    @codes.map { |code| CountryTagComponent.new(code:, name: @names[code], href: @link&.call(code)) }
  end
end
