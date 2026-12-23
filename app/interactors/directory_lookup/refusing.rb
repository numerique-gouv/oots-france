module DirectoryLookup
  module Refusing
    private

    def refuse(error)
      raise error if error.outage?

      fail_with_error(:common_services_refused, errors: [error.message],
        nothing_published: error.nothing_published?)
    end
  end
end
