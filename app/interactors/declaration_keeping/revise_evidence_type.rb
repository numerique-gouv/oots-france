module DeclarationKeeping
  # An evidence type rewritten in place: its classification and its service's
  # identifier stay, since the links, the comparison and the directories
  # all name them (chapter 3.1.6 §6.3.1: « for every DataServiceEvidenceType a
  # corresponding EvidenceType must exist »).
  class ReviseEvidenceType < Gesture
    private

    def keep
      evidence_type = context.evidence_type
      evidence_type.update!(**revised(evidence_type))
      revise_service(evidence_type.data_service)
      evidence_type.evidence_type_lists.select(&:single?).each { |list| list.update!(names: list.names.merge(single_names(evidence_type))) }
    end

    def revise_service(service)
      service.update!(
        **revised(service), level_of_assurance: context.attributes[:level_of_assurance],
        distributions: Declared::DataService.distributions_for(context.attributes[:formats], kept: service.distributions),
      )
    end

    # Only English and French are written here: what the directories publish
    # in another language stays as it was read.
    def revised(record)
      context.attributes.slice(:titles, :descriptions).to_h { |name, given| [name, record.public_send(name).merge(given).compact_blank] }
    end
  end
end
