class BelgianExampleApplicationForm < ExampleApplicationForm
  PROFESSIONS = %w[
    nurse physiotherapist speech_therapist occupational_therapist dietitian podiatrist audiologist
    medical_laboratory_technician
  ].freeze
  POSTAL_CODE = /\A\d{4}\z/
end
