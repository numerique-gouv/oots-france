require 'rails_helper'

RSpec.describe DeclarationSubmitting::Await do
  subject(:awaited) { described_class.call(submission:, clock:, pause:) }

  let(:submission) { create(:lcm_submission, sent_at: Time.zone.parse('2026-12-02T10:00:00Z')) }
  let(:clock) { instance_double(Clock, now: submission.sent_at + 1.minute) }
  let(:pauses) { [] }
  let(:pause) { ->(seconds) { pauses << seconds } }

  before { allow(Settings).to receive(:lcm_response_timeout).and_return(60.minutes) }

  it 'waits until the worker settles the submission, and hands back its response' do
    response = LcmResponse.create!(submission:, received_at: submission.sent_at, status: LcmResponseParser::FAILURE)
    pause = lambda do |seconds|
      pauses << seconds
      submission.class.find(submission.id).settle!(LcmSubmission::FAILED)
    end

    outcome = described_class.call(submission:, clock:, pause:)

    expect(outcome).to have_attributes(outcome: :failed, response:)
    expect(pauses).to eq([5.seconds])
  end

  it 'stops on a response received since the submission left that names no submission' do
    stray = LcmResponse.create!(received_at: submission.sent_at + 30.seconds, status: LcmResponseParser::FAILURE)

    expect(awaited).to have_attributes(outcome: :unattributed, response: stray)
  end

  it 'ignores a response left unattributed before the submission left' do
    LcmResponse.create!(received_at: submission.sent_at - 1.minute, status: LcmResponseParser::FAILURE)
    allow(clock).to receive(:now).and_return(submission.sent_at + 60.minutes)

    expect(awaited.outcome).to eq(:unanswered)
  end

  it 'goes on waiting past a response that names another request, and reports it at the deadline' do
    named = LcmResponse.create!(received_at: submission.sent_at + 30.seconds, request_id: 'urn:uuid:ffffffff-0000-4000-8000-000000000000')
    times = [submission.sent_at + 1.minute, submission.sent_at + 60.minutes]
    allow(clock).to receive(:now) { times.shift || times.last }

    expect(awaited).to have_attributes(outcome: :unattributed, response: named)
    expect(pauses).to eq([5.seconds])
  end

  it 'hands back the response that settled the submission, not a later one' do
    settling = LcmResponse.create!(submission:, received_at: submission.sent_at + 1.minute, status: LcmResponseParser::FAILURE)
    LcmResponse.create!(submission:, received_at: submission.sent_at + 2.minutes, status: LcmResponseParser::SUCCESS)
    submission.settle!(LcmSubmission::FAILED)

    expect(awaited).to have_attributes(outcome: :failed, response: settling)
  end

  it 'says the submission unanswered once the deadline is past' do
    allow(clock).to receive(:now).and_return(submission.sent_at + 60.minutes)

    expect(awaited.outcome).to eq(:unanswered)
  end
end
