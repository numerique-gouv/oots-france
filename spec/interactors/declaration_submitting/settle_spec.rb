require 'rails_helper'

RSpec.describe DeclarationSubmitting::Settle do
  subject(:settle) { described_class.call!(message:) }

  let!(:submission) { create(:lcm_submission) }

  before { allow(Settings).to receive(:lcm_party).and_return('CS-LCM-AP') }

  context 'when a success names the submission' do
    let(:message) { lcm_envelope(lcm_success(submission.request_id)) }

    it 'settles it in success, and keeps the response with it' do
      settle

      expect(submission.reload).to be_succeeded
      expect(submission.responses.sole).to have_attributes(action: 'SubmitObjectsResponse', request_id: submission.request_id,
        status: LcmResponseParser::SUCCESS, content: lcm_success(submission.request_id))
    end

    it 'keeps of the submission its instant, its message, its state and the response, nothing more' do
      settle

      expect(LcmSubmission.column_names).to match_array(%w[id request_id state message_id opened_at sent_at header message refusal failure failure_details origin created_at updated_at])
      expect(submission.reload.responses).to be_present
    end
  end

  context 'when a failure names the submission' do
    let(:message) do
      lcm_envelope(lcm_failure(submission.request_id, detail: 'R-LCM-SUB-S059'), action: 'ExceptionResponse')
    end

    it 'settles it in failure, keeping the code, the message and the detail' do
      settle

      expect(submission.reload).to be_failed
      expect(submission.responses.sole.exceptions.sole)
        .to include('code' => 'LCM:ERR:0001', 'message' => 'Soumission refusée', 'detail' => 'R-LCM-SUB-S059')
    end
  end

  context 'when the refusal is an AuthorizationException' do
    let(:message) do
      lcm_envelope(lcm_failure(submission.request_id, type: 'rs:AuthorizationExceptionType'), action: 'ExceptionResponse')
    end

    it 'settles it in failure, keeping that type' do
      settle

      expect(submission.reload).to be_failed
      expect(submission.responses.sole.exceptions.sole['type']).to eq('AuthorizationExceptionType')
    end
  end

  context 'when the body is not a registry response' do
    let(:message) { lcm_envelope('<autre/>') }

    it 'settles the one pending submission as unreadable, keeping what came' do
      settle

      expect(submission.reload).to be_unreadable
      expect(submission.responses.sole.content).to eq('<autre/>')
    end
  end

  context 'when a success comes under the action of a failure' do
    let(:message) { lcm_envelope(lcm_success(submission.request_id), action: 'ExceptionResponse') }

    it 'never infers a success' do
      settle

      expect(submission.reload).to be_unreadable
    end
  end

  # `R-LCM-SUC-003` (FATAL) requires the `requestId` of a success.
  context 'when a success names no request' do
    let(:message) { lcm_envelope(lcm_success('').sub(' requestId=""', '')) }

    it 'never settles the one pending submission in success' do
      settle

      expect(submission.reload).to be_unreadable
    end
  end

  context 'when the requestId names no submission' do
    let(:message) { lcm_envelope(lcm_failure('urn:uuid:ffffffff-0000-4000-8000-000000000000'), action: 'ExceptionResponse') }

    it 'settles nothing, and keeps the response unattributed' do
      settle

      expect(submission.reload).to be_pending
      expect(LcmResponse.unattributed.count).to eq(1)
    end
  end

  context 'when a second answer names a submission already settled' do
    let!(:submission) { create(:lcm_submission, state: LcmSubmission::SUCCEEDED) }
    let(:message) { lcm_envelope(lcm_failure(submission.request_id), action: 'ExceptionResponse') }

    it 'keeps it with the submission, whose outcome stands' do
      settle

      expect(submission.reload).to be_succeeded
      expect(submission.responses.count).to eq(1)
    end
  end

  context 'when the body carries bytes a text column refuses' do
    let(:message) { lcm_envelope("<autre>\u0000\xFF</autre>".b) }

    it 'keeps the response all the same' do
      settle

      expect(submission.reload).to be_unreadable
      expect(submission.responses.sole.content).to start_with('<autre>')
    end
  end

  context 'when the body is missing from the envelope' do
    let(:message) do
      envelope = lcm_envelope(lcm_success(submission.request_id))
      RetrievedMessageParser.new(envelope.raw.sub(%r{<payload .*</payload>}m, ''))
    end

    it 'settles the one pending submission as unreadable, keeping the envelope' do
      settle

      expect(submission.reload).to be_unreadable
      expect(submission.responses.sole.content).to include('MessageInfo')
    end
  end

  context 'when the base refuses the response' do
    let(:message) { lcm_envelope(lcm_success(submission.request_id)) }

    before do
      allow(LcmResponse).to receive(:create!).and_raise(ActiveRecord::StatementInvalid, 'refus')
      allow(Rails.logger).to receive(:error)
    end

    it 'logs what came, the gateway holding it no longer, and fails' do
      expect { settle }.to raise_error(ActiveRecord::StatementInvalid)
      expect(Rails.logger).to have_received(:error).with(include('perdue').and(include(lcm_success(submission.request_id))))
    end
  end

  context 'when a failure comes under the action of a success' do
    let(:message) { lcm_envelope(lcm_failure(submission.request_id)) }

    it 'settles it as unreadable, never as a failure the action does not announce' do
      settle

      expect(submission.reload).to be_unreadable
      expect(submission.responses.count).to eq(1)
    end
  end

  context 'when the answer arrives after the deadline' do
    let!(:submission) { create(:lcm_submission, sent_at: 3.days.ago) }
    let(:message) { lcm_envelope(lcm_success(submission.request_id)) }

    it 'settles it all the same' do
      settle

      expect(submission.reload).to be_succeeded
    end
  end

  context 'when a failure names no request' do
    let(:message) { lcm_envelope(lcm_failure(code: 'LCM:ERR:0003'), action: 'ExceptionResponse') }

    it 'settles the one submission pending' do
      settle

      expect(submission.reload).to be_failed
    end

    context 'with another submission still pending, left unanswered' do
      let!(:unanswered) { create(:lcm_submission, sent_at: 3.days.ago) }

      it 'settles neither, and keeps the response unattributed' do
        settle

        expect([submission.reload, unanswered.reload]).to all(be_pending)
        expect(LcmResponse.unattributed.sole.exceptions.sole['code']).to eq('LCM:ERR:0003')
      end
    end
  end

  context 'when an unreadable body comes with two submissions pending' do
    let(:message) { lcm_envelope('<autre/>') }

    before { create(:lcm_submission, sent_at: 3.days.ago) }

    it 'settles neither, and keeps the response unattributed' do
      settle

      expect(LcmSubmission.pending.count).to eq(2)
      expect(LcmResponse.unattributed.sole.content).to eq('<autre/>')
    end
  end

  # Chapter 3.6.3 §3.6 names the sender of a response, `CS-LCM-AP`.
  context 'when a failure naming no request comes from the LCM access point' do
    let(:message) { lcm_envelope(lcm_failure(code: 'LCM:ERR:0003'), action: 'ExceptionResponse') }

    it 'settles the one submission pending, and keeps where the response came from' do
      settle

      expect(submission.reload).to be_failed
      expect(submission.responses.sole).to be_from_lcm_party
    end
  end

  context 'when the LCM access point is written without a type' do
    let(:message) { lcm_envelope(lcm_failure(code: 'LCM:ERR:0003'), action: 'ExceptionResponse', sender_type: nil) }

    it 'settles the one submission pending all the same' do
      settle

      expect(submission.reload).to be_failed
    end
  end

  context 'when a failure naming no request comes from another access point' do
    let(:message) { lcm_envelope(lcm_failure(code: 'LCM:ERR:0003'), action: 'ExceptionResponse', sender: 'AP_DE_01') }

    before { allow(Rails.logger).to receive(:warn) }

    it 'settles nothing, and keeps the response unattributed and marked as foreign' do
      settle

      expect(submission.reload).to be_pending
      expect(LcmResponse.unattributed.sole).not_to be_from_lcm_party
    end

    it 'names the sender in the log' do
      settle

      expect(Rails.logger).to have_received(:warn).with(include('AP_DE_01'))
    end
  end

  context 'when an unreadable body comes from another access point' do
    let(:message) { lcm_envelope('<autre/>', sender: 'AP_DE_01') }

    it 'settles nothing, and keeps the response unattributed' do
      settle

      expect(submission.reload).to be_pending
      expect(LcmResponse.unattributed.sole.content).to eq('<autre/>')
    end
  end

  context 'when a success naming the submission comes from another access point' do
    let(:message) { lcm_envelope(lcm_success(submission.request_id), sender: 'AP_DE_01') }

    it 'settles it in success all the same' do
      settle

      expect(submission.reload).to be_succeeded
    end
  end

  context 'when the deployment declares no LCM party' do
    let(:message) { lcm_envelope(lcm_failure(code: 'LCM:ERR:0003'), action: 'ExceptionResponse') }

    before do
      allow(Settings).to receive(:lcm_party).and_raise(ConfigurationError, 'LCM_PARTY manquante')
      allow(Rails.logger).to receive(:warn)
    end

    it 'takes the response in, unattributed, and leaves the submission pending' do
      settle

      expect(submission.reload).to be_pending
      expect(LcmResponse.unattributed.sole).not_to be_from_lcm_party
    end

    it 'says in the log that the variable is missing' do
      settle

      expect(Rails.logger).to have_received(:warn).with(include('LCM_PARTY manquante'))
    end

    context 'with a success naming the submission' do
      let(:message) { lcm_envelope(lcm_success(submission.request_id)) }

      it 'settles it in success all the same' do
        settle

        expect(submission.reload).to be_succeeded
      end
    end
  end
end
