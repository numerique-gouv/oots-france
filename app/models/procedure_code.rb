# `00` is the OOTS system check, and the only code absent from the `Procedures`
# list: `R-EDM-REQ-C003` (FATAL) admits it beside the list rather than in it —
# "For testing purposes the code '00' can be used".
#
# `T1` is the example chapter 1 §4.1 gives of applying for a tertiary education
# financing. `R1` is answered with a deferral whatever it asks for, so that the
# announcement of chapter 4.5.2 is produced somewhere: no chapter asks France
# for it, it is a demonstration.
module ProcedureCode
  # The `Procedures` code list published with the TDD, which `R-EDM-REQ-C081`
  # and `C091` hold the sectoral attributes of an authorised representative to —
  # the scope of a power of representation being said in procedures. `00` is
  # beside the list and not in it — both assertions add it by an alternation, as
  # `C003` does.
  PUBLISHED = %w[
    R1 S1 T1 T2 T3 U1 U2 U3 U4 V1 V2 V3 V4 V5 W1 W2 X1 X2 X3 X4 X5 X6 X7 X9 X10 X11 AK1 AL1 AM1
  ].freeze

  SYSTEM_CHECK = '00'.freeze
  STUDY_FINANCING = 'T1'.freeze
  BIRTH_REGISTRATION = 'R1'.freeze
  DIPLOMA_RECOGNITION = 'T3'.freeze

  # What a request may name in its `Procedure` slot without breaking
  # `R-EDM-REQ-C003` (FATAL).
  ADMITTED = [*PUBLISHED, SYSTEM_CHECK].freeze

  def self.admitted?(code) = code.in?(ADMITTED)

  def self.ordered(declared:)
    others = ADMITTED - [SYSTEM_CHECK]
    first, rest = others.partition { |code| code.in?(declared) }

    [SYSTEM_CHECK, *by_code(first), *by_code(rest)]
  end

  def self.by_code(codes) = codes.sort_by { |code| [code[/\A\D*/], code[/\d+\z/].to_i] }
  private_class_method :by_code

  def self.deferred?(code) = code == BIRTH_REGISTRATION
end
