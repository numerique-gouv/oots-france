require 'rails_helper'

# The wiring the controller and the job stopped carrying. Each step gives itself
# the infrastructure it uses, so nothing outside has to be kept in step with it
# — and nothing else in the suite would notice a default that changed class,
# every other spec injecting its collaborator.
#
# The three most wanted live on `ApplicationInteractor` and are asked of it
# directly; what only two steps want is asked of one of those two.
RSpec.describe 'Les dépendances par défaut des interactors' do
  # `send`, these being private: they are for the steps that inherit them, not
  # for a caller. What is public is the keyword a caller passes instead.
  describe 'celles que porte ApplicationInteractor' do
    subject(:interactor) { Class.new(ApplicationInteractor).new(context) }

    let(:context) { Interactor::Context.build }

    it 'donne la passerelle, le générateur et le journal' do
      expect([interactor.send(:gateway), interactor.send(:uuid), interactor.send(:audit_trail)])
        .to match([an_instance_of(DomibusClient), an_instance_of(UuidGenerator), an_instance_of(AuditTrail)])
    end

    it 'honore ceux qu\'on lui passe' do
      trail = instance_double(AuditTrail)
      passed = Class.new(ApplicationInteractor).new(Interactor::Context.build(audit_trail: trail))

      expect(passed.send(:audit_trail)).to be(trail)
    end

    # Sur le contexte et non en mémo d'instance : deux étapes d'une même chaîne
    # doivent frapper leurs identifiants avec le même générateur.
    it 'les dépose sur le contexte, pour toute la chaîne' do
      expect { interactor.send(:uuid) }.to change(context, :uuid).from(nil).to(an_instance_of(UuidGenerator))
    end
  end

  # The token opener carries the directory of requesters, and the step builds
  # it when it is given none: what it then refuses proves it was asked.
  it 'se donne un ouvreur de jeton quand on ne lui en passe pas' do
    result = EvidenceRequest::OpenToken.call(token: 'pas un jeton')

    expect(result.token_opener).to be_a(BeneficiaryToken)
    expect(result.error[:key]).to eq(:invalid_token)
  end

  it 'honore celui qu\'on lui passe' do
    token_opener = instance_double(BeneficiaryToken)
    allow(token_opener).to receive(:open).and_raise(InvalidTokenError, 'illisible')

    result = EvidenceRequest::OpenToken.call(token: 'un-jeton', token_opener:)

    expect(result.token_opener).to be(token_opener)
  end

  # Le partage, vu d'une vraie étape : celle-ci se sert du générateur que la
  # précédente a déposé, ce qui est ce qui rend un message sortant comparable
  # dès qu'une spec fige le générateur.
  it 'partage un seul générateur d\'identifiants sur toute une chaîne' do
    provider = build(:evidence_provider)
    context = Interactor::Context.build(conversation_id: nil, procedure_code: '00',
      country_code: 'FI', requester: build(:evidence_requester), requirement: build(:requirement), provider:,
      recipient: provider.access_point, data_service: build(:data_service), evidence_type: build(:evidence_type),
      preview_possible: false)

    EvidenceRequest::OpenExchange.call(context)
    minted = context.uuid

    expect(minted).to be_a(UuidGenerator)
    expect { EvidenceRequest::OpenExchange.call(context) }.not_to change { context.uuid }.from(minted)
  end
end
