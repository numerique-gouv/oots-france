FactoryBot.define do
  factory :journal_reading do
    administrator_email { 'agent@example.gouv.fr' }
    kind { 'event' }
    audit_event_id { 1 }
  end
end
