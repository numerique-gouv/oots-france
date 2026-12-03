# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_03_120000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "administrators", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "email", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_administrators_on_email", unique: true
  end

  create_table "audit_events", force: :cascade do |t|
    t.string "conversation_id"
    t.string "country_code"
    t.datetime "created_at", null: false
    t.text "detail"
    t.string "ebms_action"
    t.text "ebms_header"
    t.string "edm_error_code"
    t.string "event_type", null: false
    t.string "evidence_content_id"
    t.string "evidence_digest"
    t.string "evidence_identifier"
    t.string "evidence_mime_type"
    t.string "evidence_requester_id"
    t.text "evidence_subject"
    t.string "evidence_subject_key"
    t.string "evidence_type_id"
    t.string "exchange_id"
    t.string "message_id"
    t.datetime "occurred_at", null: false
    t.text "preview_location"
    t.string "procedure_code"
    t.string "providing_authority_id"
    t.string "providing_authority_scheme"
    t.text "regrep_body"
    t.string "regrep_mime_type"
    t.string "request_id"
    t.string "requesting_authority_id"
    t.string "requesting_authority_scheme"
    t.string "response_id"
    t.index ["conversation_id"], name: "index_audit_events_on_conversation_id"
    t.index ["evidence_subject_key"], name: "index_audit_events_on_evidence_subject_key"
    t.index ["exchange_id"], name: "index_audit_events_on_exchange_id"
    t.index ["occurred_at"], name: "index_audit_events_on_occurred_at"
    t.index ["request_id"], name: "index_audit_events_on_request_id"
  end

  create_table "connectivity_tests", force: :cascade do |t|
    t.string "party_name", null: false
    t.string "party_identifier", null: false
    t.string "party_identifier_type", null: false
    t.string "outcome", default: "pending", null: false
    t.datetime "requested_at", null: false
    t.string "message_id"
    t.string "error_code"
    t.text "error_detail"
    t.text "submission_refusal"
    t.datetime "verdict_read_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["party_name"], name: "index_connectivity_tests_on_party_name", unique: true
  end

  create_table "declared_access_services", force: :cascade do |t|
    t.uuid "registry_object_id", default: -> { "gen_random_uuid()" }, null: false
    t.string "identifier", null: false
    t.string "scheme_id", null: false
    t.jsonb "names", default: {}, null: false
    t.jsonb "conforms_to", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["registry_object_id"], name: "index_declared_access_services_on_registry_object_id", unique: true
    t.index ["scheme_id", "identifier"], name: "index_declared_access_services_on_scheme_id_and_identifier", unique: true
  end

  create_table "declared_data_services", force: :cascade do |t|
    t.uuid "registry_object_id", default: -> { "gen_random_uuid()" }, null: false
    t.string "identifier", null: false
    t.bigint "evidence_type_id", null: false
    t.jsonb "titles", default: {}, null: false
    t.jsonb "descriptions", default: {}, null: false
    t.jsonb "distributions", default: [], null: false
    t.string "level_of_assurance"
    t.jsonb "notes", default: {}, null: false
    t.bigint "evidence_provider_id", null: false
    t.bigint "access_service_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["access_service_id"], name: "index_declared_data_services_on_access_service_id"
    t.index ["evidence_provider_id"], name: "index_declared_data_services_on_evidence_provider_id"
    t.index ["evidence_type_id"], name: "index_declared_data_services_on_evidence_type_id"
    t.index ["identifier"], name: "index_declared_data_services_on_identifier", unique: true
    t.index ["registry_object_id"], name: "index_declared_data_services_on_registry_object_id", unique: true
  end

  create_table "declared_evidence_providers", force: :cascade do |t|
    t.uuid "registry_object_id", default: -> { "gen_random_uuid()" }, null: false
    t.string "identifier", null: false
    t.string "scheme_id", null: false
    t.jsonb "names", default: {}, null: false
    t.jsonb "address", default: {}, null: false
    t.string "country"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["registry_object_id"], name: "index_declared_evidence_providers_on_registry_object_id", unique: true
    t.index ["scheme_id", "identifier"], name: "index_declared_evidence_providers_on_scheme_id_and_identifier", unique: true
  end

  create_table "declared_evidence_type_lists", force: :cascade do |t|
    t.uuid "registry_object_id", default: -> { "gen_random_uuid()" }, null: false
    t.string "identifier", null: false
    t.jsonb "names", default: {}, null: false
    t.string "match_type"
    t.jsonb "match_descriptions", default: {}, null: false
    t.string "country"
    t.bigint "requirement_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["identifier"], name: "index_declared_evidence_type_lists_on_identifier", unique: true
    t.index ["registry_object_id"], name: "index_declared_evidence_type_lists_on_registry_object_id", unique: true
    t.index ["requirement_id"], name: "index_declared_evidence_type_lists_on_requirement_id"
  end

  create_table "declared_evidence_type_lists_evidence_types", id: false, force: :cascade do |t|
    t.bigint "evidence_type_list_id", null: false
    t.bigint "evidence_type_id", null: false
    t.index ["evidence_type_id"], name: "idx_on_evidence_type_id_674baef9d4"
    t.index ["evidence_type_list_id", "evidence_type_id"], name: "index_declared_lists_evidence_types", unique: true
  end

  create_table "declared_evidence_types", force: :cascade do |t|
    t.uuid "registry_object_id", default: -> { "gen_random_uuid()" }, null: false
    t.string "classification", null: false
    t.jsonb "titles", default: {}, null: false
    t.jsonb "descriptions", default: {}, null: false
    t.jsonb "distributions", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["classification"], name: "index_declared_evidence_types_on_classification", unique: true
    t.index ["registry_object_id"], name: "index_declared_evidence_types_on_registry_object_id", unique: true
  end

  create_table "declared_reference_frameworks", force: :cascade do |t|
    t.uuid "registry_object_id", default: -> { "gen_random_uuid()" }, null: false
    t.string "identifier", null: false
    t.jsonb "titles", default: {}, null: false
    t.jsonb "descriptions", default: {}, null: false
    t.string "procedure_code"
    t.string "country"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["identifier"], name: "index_declared_reference_frameworks_on_identifier", unique: true
    t.index ["registry_object_id"], name: "index_declared_reference_frameworks_on_registry_object_id", unique: true
  end

  create_table "declared_reference_frameworks_requirements", id: false, force: :cascade do |t|
    t.bigint "reference_framework_id", null: false
    t.bigint "requirement_id", null: false
    t.index ["reference_framework_id", "requirement_id"], name: "index_declared_frameworks_requirements", unique: true
    t.index ["requirement_id"], name: "idx_on_requirement_id_d97f36d5c7"
  end

  create_table "declared_requirements", force: :cascade do |t|
    t.uuid "registry_object_id", default: -> { "gen_random_uuid()" }, null: false
    t.string "identifier", null: false
    t.jsonb "names", default: {}, null: false
    t.jsonb "descriptions", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["identifier"], name: "index_declared_requirements_on_identifier", unique: true
    t.index ["registry_object_id"], name: "index_declared_requirements_on_registry_object_id", unique: true
  end

  create_table "demo_cards", force: :cascade do |t|
    t.string "journey_id", null: false
    t.string "requirement_uuid", null: false
    t.string "country_code", null: false
    t.string "requirement_id"
    t.string "requirement_name"
    t.string "requirement_language"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "added_at"
    t.string "evidence_type_list_id"
    t.jsonb "evidence_types", default: [], null: false
    t.index ["journey_id", "requirement_uuid"], name: "index_demo_cards_on_journey_id_and_requirement_uuid", unique: true
  end

  create_table "demo_requests", force: :cascade do |t|
    t.string "conversation_id", null: false
    t.string "country_code"
    t.datetime "created_at", null: false
    t.binary "evidence"
    t.string "evidence_digest"
    t.datetime "evidence_received_at"
    t.string "evidence_type_language"
    t.string "evidence_type_name"
    t.string "exchange_id", null: false
    t.string "journey_id", null: false
    t.string "procedure_language"
    t.string "procedure_name"
    t.string "provider_language"
    t.string "provider_name"
    t.string "requirement_id"
    t.string "requirement_language"
    t.string "requirement_name"
    t.string "requirement_uuid", null: false
    t.datetime "updated_at", null: false
    t.string "specification"
    t.text "preview_address"
    t.string "preview_method"
    t.text "preview_body"
    t.datetime "returned_at"
    t.string "procedure_code"
    t.string "evidence_type_id"
    t.jsonb "provider_classifications", default: {}, null: false
    t.string "evidence_type_list_id"
    t.jsonb "preview_descriptions", default: [], null: false
    t.string "evidence_mime_type"
    t.index ["exchange_id"], name: "index_demo_requests_on_exchange_id", unique: true
    t.index ["journey_id", "requirement_uuid"], name: "index_demo_requests_on_journey_id_and_requirement_uuid"
  end

  create_table "directory_snapshot_answers", force: :cascade do |t|
    t.bigint "directory_snapshot_id", null: false
    t.string "key", null: false
    t.text "body", null: false
    t.string "specification", null: false
    t.index ["directory_snapshot_id", "key"], name: "index_directory_snapshot_answers_on_snapshot_and_key", unique: true
  end

  create_table "directory_snapshots", force: :cascade do |t|
    t.datetime "taken_at"
    t.datetime "failed_at"
    t.string "failure_code"
    t.text "failure_detail"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "own_instances", default: [], null: false, array: true
    t.jsonb "absences", default: {}, null: false
    t.check_constraint "(taken_at IS NULL) <> (failed_at IS NULL)", name: "directory_snapshots_taken_or_failed"
  end

  create_table "exchanges", force: :cascade do |t|
    t.string "conversation_id", null: false
    t.string "country_code"
    t.datetime "created_at", null: false
    t.datetime "delivering_at"
    t.datetime "ebms_sent_at"
    t.string "edm_error_code"
    t.text "error_description"
    t.string "evidence_requester_id"
    t.string "exchange_id", null: false
    t.boolean "incoming", default: false, null: false
    t.datetime "presumed_at"
    t.text "preview_location"
    t.string "procedure_code"
    t.string "request_id"
    t.datetime "response_available_at"
    t.datetime "settled_at"
    t.string "specification"
    t.string "status", default: "pending", null: false
    t.datetime "updated_at", null: false
    t.jsonb "request_basis"
    t.jsonb "preview_descriptions"
    t.string "preview_method"
    t.string "return_token"
    t.text "resume_location"
    t.datetime "preview_confirmed_at"
    t.string "request_message_id"
    t.index ["conversation_id"], name: "index_exchanges_on_conversation_id"
    t.index ["exchange_id"], name: "index_exchanges_on_exchange_id", unique: true
    t.index ["request_message_id"], name: "index_exchanges_on_request_message_id"
    t.index ["return_token"], name: "index_exchanges_on_return_token", unique: true
    t.index ["status"], name: "index_exchanges_on_status"
  end

  create_table "good_job_batches", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.integer "callback_priority"
    t.text "callback_queue_name"
    t.datetime "created_at", null: false
    t.text "description"
    t.datetime "discarded_at"
    t.datetime "enqueued_at"
    t.datetime "finished_at"
    t.datetime "jobs_finished_at"
    t.text "on_discard"
    t.text "on_finish"
    t.text "on_success"
    t.jsonb "serialized_properties"
    t.datetime "updated_at", null: false
  end

  create_table "good_job_executions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "active_job_id", null: false
    t.datetime "created_at", null: false
    t.interval "duration"
    t.text "error"
    t.text "error_backtrace", array: true
    t.integer "error_event", limit: 2
    t.datetime "finished_at"
    t.text "job_class"
    t.uuid "process_id"
    t.text "queue_name"
    t.datetime "scheduled_at"
    t.jsonb "serialized_params"
    t.datetime "updated_at", null: false
    t.index ["active_job_id", "created_at"], name: "index_good_job_executions_on_active_job_id_and_created_at"
    t.index ["process_id", "created_at"], name: "index_good_job_executions_on_process_id_and_created_at"
  end

  create_table "good_job_processes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "lock_type", limit: 2
    t.jsonb "state"
    t.datetime "updated_at", null: false
  end

  create_table "good_job_settings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "key"
    t.datetime "updated_at", null: false
    t.jsonb "value"
    t.index ["key"], name: "index_good_job_settings_on_key", unique: true
  end

  create_table "good_jobs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "active_job_id"
    t.uuid "batch_callback_id"
    t.uuid "batch_id"
    t.text "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "cron_at"
    t.text "cron_key"
    t.text "error"
    t.integer "error_event", limit: 2
    t.integer "executions_count"
    t.datetime "finished_at"
    t.boolean "is_discrete"
    t.text "job_class"
    t.text "labels", array: true
    t.integer "lock_type", limit: 2
    t.datetime "locked_at"
    t.uuid "locked_by_id"
    t.datetime "performed_at"
    t.integer "priority"
    t.text "queue_name"
    t.uuid "retried_good_job_id"
    t.datetime "scheduled_at"
    t.jsonb "serialized_params"
    t.datetime "updated_at", null: false
    t.index ["active_job_id", "created_at"], name: "index_good_jobs_on_active_job_id_and_created_at"
    t.index ["batch_callback_id"], name: "index_good_jobs_on_batch_callback_id", where: "(batch_callback_id IS NOT NULL)"
    t.index ["batch_id"], name: "index_good_jobs_on_batch_id", where: "(batch_id IS NOT NULL)"
    t.index ["concurrency_key", "created_at"], name: "index_good_jobs_on_concurrency_key_and_created_at"
    t.index ["concurrency_key"], name: "index_good_jobs_on_concurrency_key_when_unfinished", where: "(finished_at IS NULL)"
    t.index ["created_at"], name: "index_good_jobs_on_created_at"
    t.index ["cron_key", "created_at"], name: "index_good_jobs_on_cron_key_and_created_at_cond", where: "(cron_key IS NOT NULL)"
    t.index ["cron_key", "cron_at"], name: "index_good_jobs_on_cron_key_and_cron_at_cond", unique: true, where: "(cron_key IS NOT NULL)"
    t.index ["finished_at"], name: "index_good_jobs_jobs_on_finished_at_only", where: "(finished_at IS NOT NULL)"
    t.index ["finished_at"], name: "index_good_jobs_on_discarded", order: :desc, where: "((finished_at IS NOT NULL) AND (error IS NOT NULL))"
    t.index ["id"], name: "index_good_jobs_on_unfinished_or_errored", where: "((finished_at IS NULL) OR (error IS NOT NULL))"
    t.index ["job_class"], name: "index_good_jobs_on_job_class"
    t.index ["labels"], name: "index_good_jobs_on_labels", where: "(labels IS NOT NULL)", using: :gin
    t.index ["locked_by_id"], name: "index_good_jobs_on_locked_by_id", where: "(locked_by_id IS NOT NULL)"
    t.index ["priority", "created_at"], name: "index_good_job_jobs_for_candidate_lookup", where: "(finished_at IS NULL)"
    t.index ["priority", "created_at"], name: "index_good_jobs_jobs_on_priority_created_at_when_unfinished", order: { priority: "DESC NULLS LAST" }, where: "(finished_at IS NULL)"
    t.index ["priority", "scheduled_at", "id"], name: "index_good_jobs_for_candidate_dequeue_unlocked", where: "((finished_at IS NULL) AND (locked_by_id IS NULL))"
    t.index ["priority", "scheduled_at", "id"], name: "index_good_jobs_on_priority_scheduled_at_unfinished", where: "(finished_at IS NULL)"
    t.index ["priority", "scheduled_at"], name: "index_good_jobs_on_priority_scheduled_at_unfinished_unlocked", where: "((finished_at IS NULL) AND (locked_by_id IS NULL))"
    t.index ["queue_name", "scheduled_at", "id"], name: "index_good_jobs_on_queue_name_priority_scheduled_at_unfinished", where: "(finished_at IS NULL)"
    t.index ["queue_name", "scheduled_at"], name: "index_good_jobs_on_queue_name_and_scheduled_at", where: "(finished_at IS NULL)"
    t.index ["queue_name"], name: "index_good_jobs_on_queue_name"
    t.index ["scheduled_at", "queue_name"], name: "index_good_jobs_on_scheduled_at_and_queue_name"
    t.index ["scheduled_at"], name: "index_good_jobs_on_scheduled_at", where: "(finished_at IS NULL)"
  end

  create_table "guests", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "email", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_guests_on_email", unique: true
  end

  create_table "lcm_responses", force: :cascade do |t|
    t.bigint "lcm_submission_id"
    t.datetime "received_at", null: false
    t.string "action"
    t.string "status"
    t.string "request_id"
    t.text "content"
    t.jsonb "exceptions", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["lcm_submission_id"], name: "index_lcm_responses_on_lcm_submission_id"
  end

  create_table "lcm_submissions", force: :cascade do |t|
    t.string "request_id", null: false
    t.string "state", null: false
    t.string "message_id"
    t.datetime "sent_at", null: false
    t.text "header", null: false
    t.text "message", null: false
    t.text "refusal"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["request_id"], name: "index_lcm_submissions_on_request_id", unique: true
  end

  create_table "presented_tokens", force: :cascade do |t|
    t.string "requester_id", null: false
    t.string "jti", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_presented_tokens_on_expires_at"
    t.index ["requester_id", "jti"], name: "index_presented_tokens_on_requester_id_and_jti", unique: true
  end

  create_table "preview_sessions", force: :cascade do |t|
    t.string "answering_exchange_id"
    t.string "conversation_id", null: false
    t.datetime "created_at", null: false
    t.text "decision"
    t.text "document"
    t.text "evidence_id"
    t.text "evidence_issued_at"
    t.string "exchange_id", null: false
    t.text "first_request"
    t.datetime "first_visited_at"
    t.string "identification"
    t.datetime "issued_at", null: false
    t.string "location", null: false
    t.boolean "lookup_pending", default: false, null: false
    t.text "return_location"
    t.string "return_method"
    t.text "second_message_id"
    t.text "second_request"
    t.datetime "second_request_sent_at"
    t.string "specification", null: false
    t.string "status", default: "pending", null: false
    t.string "token", null: false
    t.boolean "unmatched", default: false, null: false
    t.string "unobtainable"
    t.datetime "updated_at", null: false
    t.index ["location"], name: "index_preview_sessions_on_location", unique: true
    t.index ["token"], name: "index_preview_sessions_on_token", unique: true
  end

  create_table "requester_registration_procedures", force: :cascade do |t|
    t.bigint "requester_registration_id", null: false
    t.string "procedure_code", null: false
    t.text "preview_exemption_basis"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["requester_registration_id", "procedure_code"], name: "index_requester_registration_procedures_uniqueness", unique: true
  end

  create_table "requester_registrations", force: :cascade do |t|
    t.string "siret", null: false
    t.string "name", null: false
    t.string "jwks_url", null: false
    t.string "delivery_url", null: false
    t.string "origins", default: [], null: false, array: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["siret"], name: "index_requester_registrations_on_siret", unique: true
  end

  add_foreign_key "declared_data_services", "declared_access_services", column: "access_service_id"
  add_foreign_key "declared_data_services", "declared_evidence_providers", column: "evidence_provider_id"
  add_foreign_key "declared_data_services", "declared_evidence_types", column: "evidence_type_id"
  add_foreign_key "declared_evidence_type_lists", "declared_requirements", column: "requirement_id"
  add_foreign_key "declared_evidence_type_lists_evidence_types", "declared_evidence_type_lists", column: "evidence_type_list_id", on_delete: :cascade
  add_foreign_key "declared_evidence_type_lists_evidence_types", "declared_evidence_types", column: "evidence_type_id", on_delete: :cascade
  add_foreign_key "declared_reference_frameworks_requirements", "declared_reference_frameworks", column: "reference_framework_id", on_delete: :cascade
  add_foreign_key "declared_reference_frameworks_requirements", "declared_requirements", column: "requirement_id", on_delete: :cascade
  add_foreign_key "directory_snapshot_answers", "directory_snapshots", on_delete: :cascade
  add_foreign_key "lcm_responses", "lcm_submissions"
  add_foreign_key "requester_registration_procedures", "requester_registrations", on_delete: :cascade
end
