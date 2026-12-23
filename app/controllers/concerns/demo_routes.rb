module DemoRoutes
  extend ActiveSupport::Concern

  included do
    helper_method :demo_entrance, :demo_path, :public_demonstration?
  end

  private

  def demo_entrance = Demo::Entrance::CONSOLE

  def public_demonstration? = demo_entrance.public?

  def demo_path(page, entrance: demo_entrance, **)
    public_send(:"#{entrance.route_prefix}_#{page}_path", **)
  end
end
