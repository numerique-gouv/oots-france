Agent = Data.define(:email) do
  def self.demonstration = new(email: "administrateur.demonstration@#{Settings.proconnect_agent_domains.first}")

  # The **last** `@`: an address may quote one in its local part, never in its
  # domain.
  def domain
    _, at, after = email.to_s.rpartition('@')
    after.downcase.presence if at == '@'
  end

  # Equal to one of the admitted domains, to the character and regardless of
  # case — « 3.1. Restreindre au domaine email ». `numerique.gouv.fr` admits no
  # `sous.numerique.gouv.fr`: a subdomain is listed or refused.
  # https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/restriction_acces
  def admitted_by?(domains) = domains.map(&:downcase).include?(domain)

  def admitted? = admitted_by?(Settings.proconnect_agent_domains) || Guest.invited?(email)
end
