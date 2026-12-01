require 'rails_helper'

RSpec.describe DirectorySnapshot do
  let(:night) { Time.zone.local(2026, 11, 8, 2, 43) }

  describe '.record!' do
    it 'replaces the copy and its answers, and erases the failures before it' do
      first = described_class.record!(sweep({ 'a' => '<a/>' }), taken_at: night)
      described_class.record_failure!(code: nil, detail: 'Délai dépassé', failed_at: night + 1.day)

      second = described_class.record!(sweep({ 'b' => '<b/>' }), taken_at: night + 2.days)

      expect(described_class.current).to eq(second)
      expect(described_class.last_failure).to be_nil
      expect(DirectorySnapshot::Answer.pluck(:key)).to eq(['b'])
      expect(described_class.exists?(first.id)).to be(false)
    end

    it 'leaves the previous copy whole when writing the new one fails' do
      described_class.record!(sweep({ 'a' => '<a/>' }), taken_at: night)
      allow(DirectorySnapshot::Answer).to receive(:insert_all!).and_raise(ActiveRecord::StatementInvalid)

      expect { described_class.record!(sweep({ 'b' => '<b/>' }), taken_at: night + 1.day) }.to raise_error(ActiveRecord::StatementInvalid)
      expect(described_class.current.taken_at).to eq(night)
      expect(described_class.current.answer('a').body).to eq('<a/>')
    end
  end

  describe '.record_failure!' do
    it 'keeps the copy and its date, and the last failure alone, with its code' do
      described_class.record!(sweep({ 'a' => '<a/>' }), taken_at: night)
      described_class.record_failure!(code: nil, detail: 'Délai dépassé', failed_at: night + 1.day)
      described_class.record_failure!(code: 'DSD:ERR:0003', detail: 'refus', failed_at: night + 2.days)

      expect(described_class.current.taken_at).to eq(night)
      expect(described_class.failed.count).to eq(1)
      expect(described_class.last_failure).to have_attributes(failure_code: 'DSD:ERR:0003', failure_detail: 'refus')
    end
  end

  describe '#absences' do
    it 'reads back the member states the copy was taken without, by code, with what made each fail' do
      absences = { 'IT' => CommonServicesError.new('Délai dépassé'), 'AT' => CommonServicesError.new('refus', code: 'DSD:ERR:0004') }
      snapshot = described_class.record!(sweep({}, own_instances: %w[IT], absences:), taken_at: night)

      expect(snapshot.reload.own_instances).to eq(%w[IT])
      expect(snapshot.absences).to eq([
        DirectorySnapshot::Absence.new(code: 'AT', failure_code: 'DSD:ERR:0004', failure_detail: 'refus'),
        DirectorySnapshot::Absence.new(code: 'IT', failure_code: nil, failure_detail: 'Délai dépassé'),
      ])
    end
  end

  describe '#answer' do
    it 'reads back each answer with the version it was answered under' do
      answers = { 'a' => recorded('<a/>', CommonServicesSpecification::FALLBACK) }
      snapshot = described_class.record!(Directories::ProductionSweep::Result.new(answers:, own_instances: [], absences: {}),
        taken_at: night)

      expect(snapshot.answer('a')).to have_attributes(body: '<a/>', specification: 'oots-cs:v1.2')
    end

    it 'raises for a question the copy holds no answer to' do
      snapshot = described_class.record!(sweep({}), taken_at: night)

      expect { snapshot.answer('absente') }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  def sweep(bodies, own_instances: [], absences: {})
    Directories::ProductionSweep::Result.new(answers: bodies.transform_values { recorded(it) }, own_instances:, absences:)
  end
end
