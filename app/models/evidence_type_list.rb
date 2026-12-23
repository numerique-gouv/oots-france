# Evidence types that satisfy a requirement **together**, as the Evidence
# Broker groups them (chapter 3.2.4): within one list every type is needed, and
# two lists answering the same requirement are alternatives to one another.
#
# A list may also be empty on purpose: `sdg:MatchType` set to `NoMatch` is how
# a member state declares it knows no evidence of its own satisfies the
# requirement in that jurisdiction, which `EB:ERR:0001` — no information at all
# — does not say.
class EvidenceTypeList
  include ActiveModel::Model
  include ActiveModel::Attributes
  include Described

  # The only value `R-EB-EVI-C043` allows `sdg:MatchType` to take; the other
  # degrees of match the chapter describes are reserved for later releases.
  NO_MATCH = 'NoMatch'.freeze

  attribute :id, :string
  attribute :country, :string
  attribute :match_type, :string

  attr_reader :descriptions, :evidence_types, :match_descriptions

  def initialize(attributes = {})
    @descriptions = attributes.delete(:descriptions) || {}
    @evidence_types = attributes.delete(:evidence_types) || []
    @match_descriptions = attributes.delete(:match_descriptions) || {}
    super
  end

  # Chapter 3.2.4 combines the lists satisfying one requirement by `OR`, and
  # nothing in it forbids two alternatives from calling on the same evidence
  # type. By `id` and not by the object: `EvidenceType` carries no value
  # equality, so `uniq` alone would deduplicate by object identity — that is,
  # never.
  def self.distinct_evidence_types(lists) = lists.flat_map(&:evidence_types).uniq(&:id)

  # One of any two lists that call on the same types: the jurisdiction that
  # tells them apart is not shown, and chapter 3.2.4 §4.3.5 evaluates « each of
  # these lists … independently ». Compared sorted: a list is satisfied by all
  # of its types (§4.3.2), not by a sequence.
  def self.combinations(lists) = lists.select(&:published?).uniq { |list| list.evidence_types.map(&:id).sort }

  def self.reusable(lists, beside:)
    alone = alone_in(beside).map(&:id)
    distinct_evidence_types(lists).reject { |type| type.id.in?(alone) }
      .sort_by { |type| ActiveSupport::Inflector.transliterate(type.display_name).downcase }
  end

  def self.alone_in(lists) = distinct_evidence_types(lists.select { |list| list.evidence_types.one? })

  # The chapter states the equivalence in both directions: `R-EB-EVI-S015`
  # excuses an empty list only under `NoMatch`, and `NoMatch` in turn requires
  # emptiness — « In this case, EvidenceTypeList must be empty ».
  def no_match? = match_type == NO_MATCH && evidence_types.empty?

  # Deliberately not the negation of `no_match?`: a list left empty without
  # declaring itself is neither.
  def published? = evidence_types.any?

  def match_description = in_preferred_language(match_descriptions)

  # `sdg:MatchDescription` is rarely French — the chapter recommends member
  # states write it in a widely understood language — so the page that shows it
  # has to say which one it is.
  def match_description_language = chosen_language_in(match_descriptions)
end
