module Demonstration
  module BelgianExample
    class IdentificationsController < Example::IdentificationsController
      include BelgianExampleProcedure
    end
  end
end
