# The page of an error no action rendered itself, handed over by `ErrorPages`
# under the address `/<status>`.
class ErrorPagesController < ApplicationController
  include ChosenLanguage

  KINDS = { 400 => :refused, 404 => :not_found, 422 => :refused, 500 => :unexpected }.freeze

  def show
    @status = request.path_info.delete_prefix('/').to_i
    @kind = KINDS.fetch(@status)

    render :show, status: @status, formats: [:html]
  end

  private

  def page_language
    return super unless PreviewSpaceLanguage.covers?(request.get_header('action_dispatch.original_path'))

    PreviewSpaceLanguage.vary(response)
    PreviewSpaceLanguage.read(cookies, request.accept_language)
  end

  # The address of the page is `/<status>`, which no route serves: the choice
  # is made, and kept, on the home page.
  def language_switch_path(language) = root_path(locale: language)
end
