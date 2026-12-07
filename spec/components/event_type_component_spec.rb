require 'rails_helper'

RSpec.describe EventTypeComponent, type: :component do
  # The badge degrades on a type it does not know rather than raising: a page
  # that reads a regulatory trace has to render what the trace holds. This test
  # is what keeps the degradation from becoming the normal case — the day a
  # ninth event type is written, it is here that it comes up short.
  it 'gives every event type a badge' do
    expect(described_class::BADGES.keys).to match_array(AuditEvent::EVENT_TYPES)
  end

  it 'gives every event type a French label' do
    missing = AuditEvent::EVENT_TYPES.reject { |type| I18n.exists?("admin.journal.event_types.#{type}") }

    expect(missing).to be_empty
  end

  # OOTS-390, CA6: a warning, and not the error of an answer the gateway
  # refused — it may have gone through. In either language.
  it 'renders an answer with unknown outcome as a warning' do
    %i[fr en].each do |locale|
      I18n.with_locale(locale) { render_inline(described_class.new(event_type: 'answer_outcome_unknown')) }

      expect(page).to have_css('.fr-badge--warning', text: I18n.t('admin.journal.event_types.answer_outcome_unknown', locale:))
    end
  end

  it 'renders the label of the type it is given' do
    render_inline(described_class.new(event_type: 'error_received'))

    expect(page).to have_text(I18n.t('admin.journal.event_types.error_received'))
  end
end
