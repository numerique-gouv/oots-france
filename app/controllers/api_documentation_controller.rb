# `/api/docs`: the description of the requester contract rendered by Swagger
# UI, served from the application and calling nothing of another origin. Bare,
# outside the site's layout: the description is in French whatever language a
# reader chose, and a language selector there would change nothing.
class ApiDocumentationController < ApplicationController
  layout false

  def show; end
end
