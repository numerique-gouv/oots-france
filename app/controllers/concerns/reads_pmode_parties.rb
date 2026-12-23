module ReadsPmodeParties
  extend ActiveSupport::Concern

  included do
    rescue_from GatewayError, with: :render_gateway_error
  end

  private

  def pmode_parties = @pmode_parties ||= DomibusPartiesClient.new.parties

  def truststore_entries
    @truststore_entries ||= DomibusTruststoreClient.new.entries
  rescue GatewayError => e
    @truststore_error = e
    @truststore_entries = []
  end

  def access_point_rows
    AccessPointRow.all(parties: pmode_parties, tests: ConnectivityTest.all, countries: country_names,
      certificates: truststore_entries)
  end

  def render_blocks(rows) = render_fragment('admin/common_services/access_points/access_points', locals: { rows: })

  def render_gateway_error(error)
    @error = error
    render 'admin/common_services/access_points/gateway_error', status: :bad_gateway
  end
end
