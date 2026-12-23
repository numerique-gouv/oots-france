module Developers
  class IntegrationsController < ApplicationController
    include ChosenLanguage

    def show
      @guide = DeveloperGuide.new
    end

    private

    def presentation_page? = true
  end
end
