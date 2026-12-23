class DeferredContentComponent < ViewComponent::Base
  def initialize(url:, message:)
    @url = url
    @message = message
    super()
  end

  attr_reader :url, :message
end
