# A rule of chapter 4.6 a received message breaks, or the chapter itself where
# no published assertion executes its sentence.
#
# Recorded, never raised. Chapter 4.6 assigns the duty of validating to
# nobody, 4.7 §2.6.2 names no subject for the error it asks for, and chapter
# 4.5.3 opens no error path from a portal back to a provider: a response turned
# away over one of these would lose an evidence a correspondent legitimately
# sent, and tell no one.
BusinessRuleViolation = Data.define(:rule, :description) do
  # Not `to_s`, which string interpolation and `Array#join` would call on their
  # own: this one reaches for a translation, and where that happens should be
  # visible at the call.
  def sentence = I18n.t('models.business_rule_violation.sentence', rule:, description:)
end
