module AvailableEvidenceHelper
  def format_label(media_type) = media_type.to_s.split('/').last.to_s.delete_suffix('+xml').upcase
end
