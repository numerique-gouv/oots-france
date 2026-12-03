require 'rails_helper'
require 'rake'

RSpec.describe 'declaration:submit' do
  subject(:run) do
    task = Rake::Task['declaration:submit']
    task.reenable
    task.invoke
  end

  # Named after creation: FactoryBot takes an override of `message_id` for one of
  # `message`, and drops the latter.
  let(:submission) { create(:lcm_submission).tap { it.sent!('lcm@domibus.eu') } }
  let(:declaration) { french_directories.read }

  before(:context) { Rails.application.load_tasks unless Rake::Task.task_defined?('declaration:submit') }

  before do
    allow(Settings).to receive(:lcm_response_timeout).and_return(60.minutes)
    allow(DeclarationSubmitting::Submit).to receive(:call).and_return(Interactor::Context.new(submission:, declaration:))
  end

  def awaiting(outcome, response = nil)
    allow(DeclarationSubmitting::Await).to receive(:call).and_return(Interactor::Context.new(outcome:, response:))
  end

  def rereading(answers)
    reread = DeclarationSubmitting::Reread.call(declaration:, reading: french_directories(answers))
    allow(DeclarationSubmitting::Reread).to receive(:call).and_return(reread)
  end

  it 'ends on the failure with each code, message and detail' do
    awaiting(:failed, LcmResponse.new(exceptions: [{ 'type' => 'InvalidRequestExceptionType', 'code' => 'LCM:ERR:0001',
                                                     'message' => 'Soumission refusée', 'detail' => 'R-LCM-SUB-S059' }]))

    expect { run }.to raise_error(SystemExit)
      .and output(/en échec :\n  - InvalidRequestExceptionType LCM:ERR:0001 : Soumission refusée\n      R-LCM-SUB-S059/).to_stderr
      .and output(/partie \(message lcm@domibus\.eu\), en attente de la réponse/).to_stdout
  end

  it 'ends saying no answer came by the deadline' do
    awaiting(:unanswered)

    expect { run }.to raise_error(SystemExit).and output(/Aucune réponse à la soumission/).to_stderr
      .and output(/partie \(message lcm@domibus\.eu\), en attente de la réponse/).to_stdout
  end

  it 'ends saying a response could not be attributed' do
    awaiting(:unattributed, LcmResponse.new(status: LcmResponseParser::FAILURE, content: '<rs:RegistryResponse/>'))

    expect { run }.to raise_error(SystemExit).and output(/ne nomme aucune soumission attribuable/).to_stderr
      .and output(/partie \(message lcm@domibus\.eu\), en attente de la réponse/).to_stdout
  end

  context 'when the submission succeeded' do
    before { awaiting(:succeeded) }

    it 'rereads the directories and says nothing differs' do
      rereading(french_answers)

      expect { run }.to output(/en succès\.\n.*rien ne diffère/).to_stdout
    end

    it 'ends on a reading of the directories that failed, never on « rien ne diffère »' do
      rereading(french_answers.merge({ 'country-code' => 'FR' } => CommonServicesError.new('injoignable')))

      expect { run }.to raise_error(SystemExit).and output(/injoignable/).to_stderr
        .and output(/en succès\.\n\z/).to_stdout
    end

    it 'names a type the directories no longer publish' do
      rereading(french_answers.merge({ 'requirement-id' => FrenchDeclarationAnswers::REQUIREMENT, 'country-code' => 'FR' } =>
        answer('Requirement', requirement(FrenchDeclarationAnswers::REQUIREMENT, lists: [evidence_type_list(types: [student_status_type])]))))

      expect { run }.to output(/Soumis, et que les annuaires ne publient pas :\n.*\+ EvidenceType #{Regexp.escape(FrenchDeclarationAnswers::ATTESTATION)}/mo).to_stdout
    end
  end

  it 'ends on a refusal before anything left, with its wording and its reasons' do
    refused = Interactor::Context.new
    begin
      refused.fail!(error: { key: :lcm_submission_waiting, errors: [] })
    rescue Interactor::Failure
      nil
    end
    allow(DeclarationSubmitting::Submit).to receive(:call).and_return(refused)

    expect { run }.to raise_error(SystemExit).and output(/\AUne soumission LCM attend sa réponse/).to_stderr
  end

  it 'ends on what the gateway said of a submission that never left' do
    submission.not_sent!('EBMS:0003 Receiver party could not be found')
    allow(DeclarationSubmitting::Await).to receive(:call)

    expect { run }.to raise_error(SystemExit).and output(/non partie, la passerelle a refusé : EBMS:0003/).to_stderr
    expect(DeclarationSubmitting::Await).not_to have_received(:call)
  end

  it 'ends on an unreadable answer, with what came' do
    awaiting(:unreadable, LcmResponse.new(action: 'Autre', content: '<autre/>'))

    expect { run }.to raise_error(SystemExit).and output(%r{Réponse illisible .*"Autre" :\n<autre/>}).to_stderr
      .and output(/en attente de la réponse/).to_stdout
  end

  it 'says the gateway confirmed nothing, and still waits' do
    submission.unconfirmed!('execution expired')
    awaiting(:unanswered)

    expect { run }.to raise_error(SystemExit).and output(/ni confirmé ni refusé .*execution expired/).to_stdout
      .and output(/Aucune réponse .*worker/).to_stderr
  end
end
