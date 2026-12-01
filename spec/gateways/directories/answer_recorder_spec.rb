require 'rails_helper'

RSpec.describe Directories::AnswerRecorder do
  subject(:recorder) { described_class.new }

  let(:parameters) { { queryId: 'q', 'country-code': 'IT' } }

  it 'keeps each body under the key of its question, with the version it was answered under' do
    recorder.call(parameters, '<refus/>', 'oots-cs:v2.0')
    recorder.call(parameters, '<réponse/>', 'oots-cs:v1.2')

    expect(recorder.answers).to eq(
      DirectorySnapshot::Answer.key(parameters) => described_class::Recorded.new(body: '<réponse/>', specification: 'oots-cs:v1.2'),
    )
  end
end
