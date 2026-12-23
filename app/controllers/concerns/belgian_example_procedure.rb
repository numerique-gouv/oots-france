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
