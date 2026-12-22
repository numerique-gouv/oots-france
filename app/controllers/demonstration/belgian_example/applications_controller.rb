module Demonstration
  module BelgianExample
    class ApplicationsController < Example::ApplicationsController
      include BelgianExampleProcedure
    end
  end
end
