module PublicDemonstration
  extend ActiveSupport::Concern

  included do
    skip_before_action :require_administrator
  end

  def admin_section? = false

  def presentation_page? = true

  private

  def demo_entrance = Demo::Entrance::PUBLIC
end
