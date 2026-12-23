class GatewayError < StandardError
  def initialize(message, refused:)
    super(message)
    @refused = refused
  end

  def refused? = @refused
end
