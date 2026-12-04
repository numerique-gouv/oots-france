# Something the Semantic Repository names, and whose identifier is therefore a
# URL: a requirement, an evidence type classification.
#
# The console addresses its own pages by the last segment of that URL rather
# than by the URL itself. The host differs between acceptance and production —
# `sr.acc.oots.tech.ec.europa.eu` and `sr.oots.tech.ec.europa.eu` — so a path
# built from the whole identifier would not survive the move, and would have to
# be escaped into a segment on top of that.
module SemanticRepositoryAsset
  extend ActiveSupport::Concern

  # What that last segment looks like, which the pages taking one from a
  # parameter check before asking any directory about it.
  UUID = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

  # The Semantic Repository of one environment of the Common Services, `acc` or
  # `prod`: the midfix `R-EB-SUB-C001` admits names the environment, and
  # production has none.
  def self.base_url(environment)
    environment == CommonServicesInstance::PRODUCTION ? 'https://sr.oots.tech.ec.europa.eu' : "https://sr.#{environment}.oots.tech.ec.europa.eu"
  end

  def uuid = id&.split('/')&.last

  # What a page calls it. Every entry of the catalogue carries an English name,
  # but a directory is not obliged to publish one, and a row named after
  # nothing would be a row nobody can click.
  def display_name = label || uuid
end
