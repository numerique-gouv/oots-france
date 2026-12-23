module Directories
  # Resolves no record: the public page never touches the directories (chapter
  # 3.7 §4).
  #
  # `codes` leaves out a country read from the deployment's instance whose Data
  # Service Directory failed, so that what the deployment's instance declares
  # for it stays as the copy kept it.
  class RecordedInstances
    def initialize(snapshot)
      @snapshot = snapshot
    end

    def readable = @readable ||= @snapshot.own_instances.sort.index_with { nil }

    def unreadable = @unreadable ||= @snapshot.absences.to_h { |absence| [absence.code, absence.error] }

    def codes = readable.keys

    def own?(code)
      raise unreadable[code] if unreadable.key?(code)

      readable.key?(code)
    end
  end
end
