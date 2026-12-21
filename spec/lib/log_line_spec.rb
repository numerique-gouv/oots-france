require 'rails_helper'

RSpec.describe LogLine do
  # A line is read by whoever runs the deployment, whatever language the
  # browser whose request wrote it had chosen.
  it 'writes in the default locale under English' do
    line = I18n.with_locale(:en) { described_class.t('jobs.expire_exchanges_job.failed', id: 'e-1', error: 'boom') }

    expect(line).to eq(I18n.t('jobs.expire_exchanges_job.failed', id: 'e-1', error: 'boom', locale: :fr))
  end

  it 'composes in the default locale what a call it wraps translates' do
    expect(I18n.with_locale(:en) { described_class.speaking { I18n.locale } }).to eq(:fr)
  end

  describe '.one_line' do
    it 'writes each control character and line separator as its escape' do
      expect(described_class.one_line("a\nb\tc\u2028d")).to eq('a\\nb\\tc\\u2028d')
    end

    it 'drops the null character and replaces what is not UTF-8' do
      expect(described_class.one_line("a\0b\xFFc")).to eq("ab\uFFFDc")
    end

    it 'reads what is not a text as one' do
      expect(described_class.one_line(nil)).to eq('')
    end
  end
end
