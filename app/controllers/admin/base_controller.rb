module Admin
  # The administration space, which observes the exchanges and never writes
  # to them: it reads what they have already recorded and offers no action on
  # them. Three corners act: the demonstration procedure of `Admin::Demo`,
  # playing a portal rather than reading a log, the connectivity tests of
  # `Admin::CommonServices::ConnectivityTestsController`, which send a test message and open no
  # exchange, and `Admin::FrenchDeclaration`, which keeps what France declares
  # to the directories — `docs/espace_administration.md` says why they sit here.
  class BaseController < ApplicationController
    include ChosenLanguage
    include AdminAuthentication
    include DemoIdentityCookie

    def admin_section? = true
  end
end
