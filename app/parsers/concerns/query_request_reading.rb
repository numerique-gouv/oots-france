module QueryRequestReading
  include OotsNamespaces

  private

  def refuse(rule, key, **)
    raise UnreadableMessageError.new(I18n.t(key, **), detail: rule)
  end

  def query
    @query ||= at(request, './query:Query') ||
               raise(UnreadableMessageError, I18n.t('parsers.evidence_request.no_query'))
  end
end
