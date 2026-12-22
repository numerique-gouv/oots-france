module Demonstration
  module BelgianExample
    class HomeController < Example::HomeController
      include BelgianExampleProcedure
    end
  end
end
