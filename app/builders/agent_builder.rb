# The message decides the address and the classification, because the TDD put
# an address on ER, EP and ERRP (R-EDM-REQ-C073 and its counterparts), and no
# classification at all on the provider of a request.
class AgentBuilder < ApplicationBuilder
  attr_reader :identity, :names, :address, :classification

  def initialize(identity:, names: {}, address: nil, classification: nil)
    @identity = identity
    @names = names
    @address = address
    @classification = classification
  end

  protected

  def template_name = '_agent.xml.erb'
end
