module Demonstration
  module BelgianExample
    class DiplomasController < Example::DiplomasController
      include BelgianExampleProcedure
    end
  end
end
