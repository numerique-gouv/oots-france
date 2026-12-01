module Directories
  # Which countries ran an instance of their own when a copy of the
  # directories was taken, and which could not be read, as the copy kept them:
  # answers as `OwnInstances` does, resolving no record — the public page never
  # touches the directories (chapter 3.7 §4).
  #
  # `codes` are the countries the copy did not read from the deployment's
  # instance, as the sweep set them aside: a country read there whose Data
  # Service Directory failed is unreadable without being one of them, so that
  # what the deployment's instance declares for it stays as the copy kept it.
  #
  # A country whose instance failed after giving its requirements stays among
  # those read from their own: what it gave is listed, without it. So does one
  # whose record could not be read: the copy holds nothing of it, and reading
  # its catalogue raises its absence, which sets it aside as the sweep did.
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
