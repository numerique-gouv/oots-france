# A missing slot raises rather than returning nil, which would surface much
# later as a message addressed to nobody; unreadable requests are answered with
# `EDM:ERR:0003`.
module SlotReading
  include OotsNamespaces

  private

  def slot(name, scope)
    found = find_slot(name, scope)
    raise UnreadableMessageError, I18n.t('parsers.slot_reading.missing', name:) if found.nil?

    found
  end

  def find_slot(name, scope) = at(scope, "./rim:Slot[@name='#{name}']")

  def slot_text(name, scope) = slot_value(slot(name, scope), name)

  def slot_value(found, name)
    require_content(text_at(found, './rim:SlotValue/rim:Value'), 'parsers.slot_reading.empty', name:)
  end

  # `R-EDM-ERR-C022` attaches `PreviewLocation` to one severity and to no other,
  # so every ordinary error legitimately omits it. Read through `slot_text`, its
  # absence would be reported as an unreadable field on the majority of
  # arrivals, and the warnings that say a message really was malformed would be
  # lost in them.
  def optional_slot_text(name, scope)
    found = find_slot(name, scope)
    return if found.nil?

    slot_value(found, name)
  end

  def slot_content(name, scope, path)
    found = at(slot(name, scope), "./rim:SlotValue/#{path}")
    require_content(found, 'parsers.slot_reading.without', name:, path:)
  end

  def slot_elements(name, scope) = all(slot(name, scope), './rim:SlotValue/rim:Element')

  # `R-EDM-REQ-S014` counts `EvidenceProviderClassification` under `CAUTION`, so
  # a request carrying none is one nothing refuses. Read through
  # `slot_elements`, that request would be reported unreadable instead.
  def optional_slot_elements(name, scope)
    found = find_slot(name, scope)
    return [] if found.nil?

    all(found, './rim:SlotValue/rim:Element')
  end

  # Upcased, and kept only if it is shaped like a country code: a correspondent
  # writing `fr` would otherwise be stored as written, and never match a filter,
  # which upcases what it is asked. What is not a code at all is dropped rather
  # than stored unusable.
  def agent_country(agent)
    code = text_at(agent, './sdg:Address/sdg:AdminUnitLevel1').to_s.upcase

    code if code.match?(/\A[A-Z]{2}\z/)
  end

  def require_content(value, key, **)
    return value unless value.nil? || value.to_s.strip.empty?

    raise UnreadableMessageError,
      I18n.t('parsers.slot_reading.in_received_message', description: I18n.t(key, **))
  end
end
