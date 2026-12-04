module Admin
  module Journal
    # The question article 17 exists for: which of this person's data travelled.
    #
    # The criteria arrive by POST and the results are rendered in its answer: in
    # an address — a query string, or a redirect carrying them back — they would
    # land in clear in the front's access log, the browser's history and the
    # `Referer`, beside a journal that keeps them only encrypted. A GET therefore
    # searches nothing, whatever its query string says.
    class SubjectsController < BaseController
      def show
        @search = SubjectSearch.new
      end

      def create
        @search = SubjectSearch.from(params)
        @events = @search.apply(AuditEvent.all).includes(:exchange).to_a

        record_reading(:subject_search, subject_kind: @search.subject_kind, results_count: @events.size) if @search.searched?

        render :show, status: @search.errors.empty? ? :ok : :unprocessable_content
      end
    end
  end
end
