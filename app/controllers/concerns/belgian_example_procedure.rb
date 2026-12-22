# What turns a controller of the example procedure into one of the simulated
# Belgian portal (OOTS-409): the same action, under its own entrance, layout
# and form. The pages are those of the example procedure, found through the
# view prefixes the subclass inherits.
module BelgianExampleProcedure
  extend ActiveSupport::Concern

  included do
    layout 'belgian_example_procedure'
  end

  private

  def demo_entrance = Demo::Entrance::BELGIAN_EXAMPLE

  def example_form_class = BelgianExampleApplicationForm

  def card_country = nil
end
