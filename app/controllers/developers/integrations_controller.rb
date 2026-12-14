module Developers
  # The integration guide: the card in the portal's page, the server in any
  # language, the Node kit as an option, the contract without the card.
  class IntegrationsController < ApplicationController
    include ChosenLanguage

    def show
      @guide = DeveloperGuide.new
    end

    private

    def presentation_page? = true
  end
end
