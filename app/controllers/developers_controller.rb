# The public page a service provider's developer starts from: how the pieces
# fit, a quick start to a first test evidence, and where the reference lies. It
# carries the menu of the front page.
class DevelopersController < ApplicationController
  include ChosenLanguage

  def show
    @guide = DeveloperGuide.new
  end

  private

  def presentation_page? = true
end
