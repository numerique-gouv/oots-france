module TallyHelper
  COUNT = 'COUNT'.freeze
  PART = 'PART'.freeze

  def tally_forms(key, **)
    { 0 => t("#{key}.zero", **), 1 => t("#{key}.one", **), other: t("#{key}.other", **, count: COUNT) }.to_json
  end
end
