module PortalResolution
  # What the Data Service Directory answers for each evidence type of every
  # combination, by type identifier, asked once per type however many
  # requirements share it.
  #
  # Through `Directories::CommonServices#data_service`, the method a request
  # resolves its provider with: the provider named here is the one a request
  # with the same answers would address. Each type keeps its own answer, a
  # directory failing on one leaving the others standing — an entry it
  # publishes that the EDM refuses included: the portal can do nothing more
  # with it than with an outage, and the log says which it was.
  class ResolveEvidenceTypes < ApplicationInteractor
    def call
      context.outcomes = evidence_types.to_h { |type| [type.id, resolve(type)] }
    end

    private

    def evidence_types
      context.combinations.values.flatten.flat_map(&:evidence_types).uniq(&:id)
    end

    def resolve(type)
      named(common_services.data_service(type.id, context.country_code, classifications: answers_for(type)))
    rescue ProviderClassificationRequired => e
      asking(type, e.classifications)
    rescue CountryCodeNotFound
      Outcome.no_provider
    rescue CommonServicesError => e
      unanswered(type, "#{e.class} #{e.code}: #{e.message}")
    end

    def named(service)
      provider = service&.providers&.first
      return Outcome.no_provider if provider.nil?

      formats = service.distribution_formats
      return Outcome.requestable(provider, formats) if spoken?(provider)

      requested ? Outcome.unannounced_specification(provider, formats) : Outcome.line_not_spoken(provider, formats)
    end

    # Chapter 4.5.1 §2.2: the request is written in the line the access point
    # announces, and one announcing none France speaks — or not the one the
    # caller asks for — cannot be asked.
    def spoken?(provider) = provider.access_point.specification(requested).present?

    def requested = context.requested_specification

    # The questions of a `DSD:ERR:0005`, each described as chapter 3.1.4
    # §4.4.3.3 requires — its identifier names a parameter of the next query —
    # or none of them asked.
    def asking(type, questions)
      return unanswered(type, I18n.t('interactors.portal_resolution.resolve_evidence_types.no_question')) if questions.empty?

      malformed = questions.reject(&:valid?)
      return unanswered(type, malformed.flat_map { |question| question.errors.full_messages }.join(', ')) if malformed.any?

      Outcome.classification_required(questions, code_list_values(questions))
    end

    # Read at this answer, the address living no longer than the query that
    # returned it: « the lifespan of the URI is therefore limited to the DSD
    # request » (chapter 3.1.4 §4.4.3.3).
    def code_list_values(questions)
      questions.select(&:code_list?).to_h do |question|
        [question.id, classification_values.values(question.value_expression, scheme: question.scheme_id,
          language: question.question_language)]
      end
    end

    def unanswered(type, reason)
      Rails.logger.warn(LogLine.t('interactors.portal_resolution.resolve_evidence_types.unanswered',
        evidence_type: type.id, country: context.country_code, reason:))

      Outcome.directory_unanswered
    end

    def answers_for(type) = context.provider_classification_answers.to_h.fetch(type.id, {})

    def common_services = context.common_services ||= Directories::CommonServices.new

    def classification_values = context.classification_values ||= ClassificationValuesClient.new
  end
end
