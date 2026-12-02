module DeclarationKeeping
  # The comparison an administrator launches from the console, kept with its
  # time for the pages to show until the next one — or the refusal that
  # stopped it, in its place.
  class KeepComparison < ApplicationInteractor
    def call
      outcome = Compare.call(reading: context.reading)
      return DeclarationComparison.record!(outcome.difference, read_at: clock.now) if outcome.success?

      DeclarationComparison.record_failure!(refusal(outcome.error), failed_at: clock.now)
    end

    private

    def refusal(error) = [I18n.t("interactors.failures.#{error[:key]}"), *error[:errors]].join(' : ')
  end
end
