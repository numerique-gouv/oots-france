# The two unnamed classifications are « FR - Test Evidence Type » and « FR -
# Test Evidence Type for abroad », served with a test document. A type outside
# `CLASSIFICATIONS` gets `EDM:ERR:0004` — « Object not found » (chapter 4.5.3).
#
# Compared on the country and the UUID that end the classification, the
# Semantic Repository publishing it under `sr.acc.oots.tech.ec.europa.eu` in
# acceptance and `sr.oots.tech.ec.europa.eu` in production.
module ServedEvidenceType
  UNMATCHED_CLASSIFICATION = 'FR/11cb64a4-6134-4b0e-aa6b-4a90250924ab'.freeze
  STUDENT_STATUS_CLASSIFICATION = 'FR/4daaf228-43fd-43fc-9148-a416c9a22464'.freeze
  REAUTHENTICATION_WAIVED_CLASSIFICATION = 'FR/dc8598fb-b315-41a5-8002-77c4a34e61a9'.freeze

  CLASSIFICATIONS = [
    'FR/869a6748-bfc5-4de6-a0b4-ec0420f6b6a4',
    'FR/9bc466ca-d785-4b20-a5e2-0da1c0b9e931',
    UNMATCHED_CLASSIFICATION,
    STUDENT_STATUS_CLASSIFICATION,
    REAUTHENTICATION_WAIVED_CLASSIFICATION,
  ].freeze

  def self.served?(evidence_type) = CLASSIFICATIONS.any? { |classification| classified?(evidence_type, classification) }

  def self.unmatched?(evidence_type) = classified?(evidence_type, UNMATCHED_CLASSIFICATION)

  def self.student_status?(evidence_type) = classified?(evidence_type, STUDENT_STATUS_CLASSIFICATION)

  def self.reauthentication_waived?(evidence_type)
    classified?(evidence_type, REAUTHENTICATION_WAIVED_CLASSIFICATION)
  end

  # `EDM:ERR:0007` where none: chapter 4.5.1 §3.5, « only distributions which
  # the data service is able to provide can be requested ».
  def self.distribution_for(evidence_type)
    return StudentStatus.distribution_for(evidence_type) if student_status?(evidence_type)

    ServedDistribution::PDF if evidence_type.requests?(EvidenceType::PDF)
  end

  def self.classified?(evidence_type, classification) = evidence_type.id.to_s.end_with?("/#{classification}")
  private_class_method :classified?
end
