# Whoever identifies themself through ProConnect, admitted to the
# administration space or not: known here by the `email` claim alone, the one
# thing the console asks of them.
Agent = Data.define(:email) do
  # The agent the entry without ProConnect opens the space as, in development
  # and test: of the first admitted domain, so that the guard admits it as it
  # admits any other.
  def self.demonstration = new(email: "administrateur.demonstration@#{Settings.proconnect_agent_domains.first}")

  # What follows the **last** `@`: an address may quote one in its local part,
  # never in its domain. Nil for what has no `@`, or nothing after it.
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
