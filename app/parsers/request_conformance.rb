# One family of the rules chapter 4.6 applies to a received request.
# `validate!` refuses the first rule of the family it finds broken, and the
# first refusal is the one the correspondent receives: the order of the
# families is `EvidenceRequestParser#validate!`'s to keep.
class RequestConformance
  include SlotReading
  include QueryRequestReading

  def initialize(request, specification:)
    @request = request
    @specification = specification
  end

  private

  attr_reader :request, :specification
end
