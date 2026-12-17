# The FranceConnect+ France's preview space sends a browser to, to identify
# again (chapter 4.9 §2, steps 15-17): the real one wherever the deployment
# declares it, except for the preview of a request the demonstration procedure
# made for a user the fake identified, which goes to the fake. Chapter 4.9 §1
# has the user re-authenticate « using the same electronic identity » as on
# the portal, and the real one knows none of the fake's identities.
#
# That request is found by what this deployment kept of the exchange it opened
# — the preview address the `EDM:ERR:0002` brought back — and never by what the
# request received names, which a correspondent chooses.
module PreviewFranceConnect
  def self.for(preview_session)
    fake = Settings.france_connect_instance(FranceConnectInstance::FAKE)
    return fake if fake && Exchange.attested_by_fake_france_connect(preview_session.location).exists?

    Settings.preview_france_connect_instance
  end
end
