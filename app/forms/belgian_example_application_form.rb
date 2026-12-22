# What a visitor of the simulated Belgian portal filled in (OOTS-409): the form
# of the delivered portal, with the professions of the Belgian mockup (RG9) and
# a Belgian postal code, four digits (RG10).
class BelgianExampleApplicationForm < ExampleApplicationForm
  PROFESSIONS = %w[
    nurse physiotherapist speech_therapist occupational_therapist dietitian podiatrist audiologist
    medical_laboratory_technician
  ].freeze
  POSTAL_CODE = /\A\d{4}\z/
end
