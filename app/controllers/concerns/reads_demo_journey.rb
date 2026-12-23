module ReadsDemoJourney
  extend ActiveSupport::Concern
  include DemoIdentityCookie

  included do
    helper_method :demo_sign_out_path, :demo_held_identity
  end

  private

  def identity = @identity ||= demo_identity(demo_entrance)

  def journey = @journey ||= ::Demo::Journey.from_session(session[demo_entrance.journey_key])

  def journey_held? = identity&.valid? && journey&.valid?

  def walked_line?
    journey.specification.segment == params[:version] && journey.procedure_code == params[:procedure]
  end

  def demo_held_identity = (identity if journey_held?)

  # The sign-out address is that of the walk held, not that of the page: the return lands on the home of the procedure the
  # address names, and the screens the line and the procedure are chosen on name none.
  def demo_sign_out_path
    return unless journey_held?

    demo_path(:identification, version: journey.specification.segment, procedure: journey.procedure_code)
  end
end
