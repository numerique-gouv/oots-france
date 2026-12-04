# The public page that tells the decision-maker of a French service provider
# whether a procedure is concerned, what to gather before starting, and how the
# connection goes. It carries the menu of the front page.
class OnboardingController < ApplicationController
  include ChosenLanguage

  def show; end

  private

  def presentation_page? = true
end
