module Admin
  module Journal
    class BaseController < Admin::BaseController
      before_action :require_named_administrator

      private

      # `create!`: a reading whose trace could not be written fails, rather than
      # succeed with nobody knowing who made it.
      def record_reading(kind, **attributes)
        JournalReading.create!(administrator_email: signed_in_email, kind:, **attributes)
      end
    end
  end
end
