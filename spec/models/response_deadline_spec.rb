require 'rails_helper'

# Chapter 4.4.3 writes two conditionals, one per role, on a single antecedent:
# a deployment may implement no timeout at all.
RSpec.describe ResponseDeadline do
  # CA4: the « ER side » and « EP side » columns of the table, on every
  # deployment, whatever the environment says.
  describe 'the durations of the table of chapter 4.4.3' do
    it 'are 6, 15 and 41 minutes requester side, 5, 16 and 40 provider side' do
      expect([described_class::REQUESTER, described_class::REQUESTER_REDIRECTION, described_class::REQUESTER_DECISION])
        .to eq([6.minutes, 15.minutes, 41.minutes])
      expect([described_class::PROVIDER, described_class::PROVIDER_REDIRECTION, described_class::PROVIDER_DECISION])
        .to eq([5.minutes, 16.minutes, 40.minutes])
    end

    it 'apply the timeout everywhere' do
      expect(described_class).to be_handled
    end

    # « The timeout interval used by Online Procedure Portals shall be
    # configured to a value that exceeds the timeout interval of the Data
    # Service and also takes into account the time needed for transmission ».
    # Set the other way round, the side that waits gives up while the other
    # may still act. The waiting side is not always the same: the requester
    # waits for the response (T1) and for the second one (T3), the provider for
    # the second request (T2).
    it 'give the waiting side more than the other allows itself to act' do
      expect(described_class::REQUESTER).to be > described_class::PROVIDER
      expect(described_class::PROVIDER_REDIRECTION).to be > described_class::REQUESTER_REDIRECTION
      expect(described_class::REQUESTER_DECISION).to be > described_class::PROVIDER_DECISION
    end
  end

  describe 'where the deployment implements no timeout' do
    before { allow(described_class).to receive(:handled?).and_return(false) }

    it 'names no instant' do
      expect([described_class.for_requester, described_class.for_provider]).to eq([nil, nil])
    end

    # An absent timeout, and not an infinite one: no request has arrived too
    # late where none can.
    it 'holds no request to have arrived too late' do
      expect(described_class).not_to be_passed(10.years.ago)
    end
  end

  describe 'where it does' do
    # The two durations are not one: the requester gives up on an answer that
    # never came, the data service refuses a request that arrived too late.
    it 'gives each side its own duration' do
      expect(described_class.for_requester).to be_within(5.seconds).of(6.minutes.ago)
      expect(described_class.for_provider).to be_within(5.seconds).of(5.minutes.ago)
    end

    it 'holds a request older than the data service deadline to have arrived too late' do
      expect(described_class).to be_passed(6.minutes.ago)
    end

    it 'holds a request within it to be one France still owes an answer' do
      expect(described_class).not_to be_passed(4.minutes.ago)
    end
  end
end
