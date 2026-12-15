require 'rails_helper'

RSpec.describe Demo::Journey do
  subject(:journey) do
    described_class.opened(specification: EdmSpecification::V1_2, procedure_code: '00', uuid:)
  end

  let(:uuid) { instance_double(UuidGenerator, next: '11111111-0000-4000-8000-000000000001') }

  describe '.opened' do
    # OOTS-395: the conversation is OOTS-France's to name, the request card
    # sending no `conversationId`.
    it 'names the journey, and no conversation' do
      expect(journey.attributes).to eq('id' => '11111111-0000-4000-8000-000000000001',
        'specification' => EdmSpecification::V1_2, 'procedure_code' => '00')
    end
  end

  # « A click writes nothing here » is what the whole fix rests on, and it is a
  # property of the type rather than of its callers: both factories hand back an
  # instance nothing can change afterwards.
  describe 'immutability' do
    it 'refuses to be changed once opened' do
      expect { journey.id = 'un-autre' }.to raise_error(FrozenError)
    end

    it 'refuses to be changed once read back from the session' do
      read = described_class.from_session(journey.to_session)

      expect { read.procedure_code = 'T1' }.to raise_error(FrozenError)
    end

    # Frozen and still answerable: the pages that rest on it validate it at
    # every request, and read all three of its attributes.
    it 'is still readable and still validates' do
      expect(described_class.from_session(journey.to_session)).to be_valid
    end
  end

  describe '.from_session' do
    # The cookie gives back string keys, which is the shape `to_session` is
    # written in and the one this reads.
    it 'reads back what it wrote' do
      expect(described_class.from_session(journey.to_session).attributes).to eq(journey.attributes)
    end

    it 'writes the line as the identifier a cookie can hold' do
      expect(journey.to_session).to include('specification' => 'oots-edm:v1.2')
    end

    it 'reads no journey from a session holding none' do
      expect(described_class.from_session(nil)).to be_nil
    end

    # A session written under a shape this class no longer reads is no session:
    # the pages resting on it send the user back to identify themself, which is
    # what they do with `nil`.
    it 'reads no journey from a payload naming something it no longer carries' do
      expect(described_class.from_session({ 'id' => 'un-parcours', 'echanges' => {} })).to be_nil
    end
  end

  # The one condition `HoldsDemoJourney` renders on: a journey missing any of
  # the three could neither say whose cards it is following, nor in which line
  # and under which procedure they ask.
  describe 'validity' do
    it 'is valid once opened' do
      expect(journey).to be_valid
    end

    %i[id specification procedure_code].each do |attribute|
      it "is invalid without #{attribute}" do
        expect(described_class.new(journey.to_session.except(attribute.to_s))).not_to be_valid
      end
    end

    # `R-EDM-REQ-C003` (FATAL): no request may go out under it.
    it 'is invalid under a code neither the list nor the system check is' do
      expect(described_class.new(journey.to_session.merge('procedure_code' => 'Z9'))).not_to be_valid
    end
  end
end
