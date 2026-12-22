module Demonstration
  module BelgianExample
    class TokensController < Example::TokensController
      include BelgianExampleProcedure
    end
  end
end
