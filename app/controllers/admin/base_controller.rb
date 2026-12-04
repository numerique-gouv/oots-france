module Admin
  # The administration space, which observes and never writes: it reads what
  # the exchanges have already recorded and offers no action on them. Three
  # corners act: the demonstration procedure of `Admin::Demo`, playing a portal
  # rather than reading a log; the connectivity tests of
  # `Admin::CommonServices::ConnectivityTestsController`, which send a test message and open no
  # exchange; and the evidence type form of
  # `Admin::Declaration::EvidenceTypesController`, which submits what France
  # publishes to the directories — `docs/espace_administration.md` says why all
  # three sit here.
  class BaseController < ApplicationController
    include ChosenLanguage
    include AdminAuthentication
    include DemoIdentityCookie

    def admin_section? = true
  end
end
