# The registration of the scenarios' requester, written where the *server* reads
# it, for the reason `ServerExchange` gives: the scenarios and the server do not
# share a database. Two bare tables rather than `RequesterRegistration` itself,
# whose procedures would otherwise be written to the scenarios' own database.
module ServerRequesterRegistration
  class Base < ApplicationRecord
    self.abstract_class = true

    establish_connection(ActiveRecord::Base.configurations.configs_for(env_name: 'development', name: 'primary'))
  end

  class Registration < Base
    self.table_name = 'requester_registrations'
  end

  class Procedure < Base
    self.table_name = 'requester_registration_procedures'
  end

  # Replaced rather than kept: what the scenarios register is what they ask
  # under, whatever an earlier run left.
  def self.register(siret:, url:, procedures:)
    Base.transaction do
      Registration.where(siret:).find_each { |found| Procedure.where(requester_registration_id: found.id).delete_all }
      Registration.where(siret:).delete_all

      registration = Registration.create!(siret:, name: 'Requêteur de test', jwks_url: "#{url}/auth/cles_publiques",
        delivery_url: "#{url}/oots/document", origins: [])
      procedures.each do |procedure_code, preview_exemption_basis|
        Procedure.create!(requester_registration_id: registration.id, procedure_code:, preview_exemption_basis:)
      end

      registration
    end
  end
end
