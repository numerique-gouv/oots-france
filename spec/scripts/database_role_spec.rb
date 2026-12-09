require 'rails_helper'

# The script is exercised as it ships — sourced by `sh`, the way the `web` and
# `worker` services source it — because sourcing is the whole of what it does:
# change the environment of the process that reads it. It is the entry point by
# which those two connect with the restricted role, so a regression in it would
# take the engine-level guarantee away with nothing to show for it.
RSpec.describe 'bin/database_role' do
  let(:script) { File.expand_path('../../bin/database_role', __dir__) }
  let(:application) do
    {
      'UTILISATEUR_APPLICATIF_BASE_DE_DONNEES' => 'applicatif',
      'MOT_DE_PASSE_APPLICATIF_BASE_DE_DONNEES' => 'secret_applicatif',
    }
  end

  # `unsetenv_others` so the suite's own environment cannot supply a variable an
  # example means to leave empty.
  def flag_of(environment)
    read = %(printf '%s' "${CONNEXION_APPLICATIVE_BASE_DE_DONNEES-absent}")
    IO.popen(environment, ['sh', '-c', ". #{script} && #{read}"], unsetenv_others: true, &:read)
  end

  # What `config/database.yml` renders for the process, under the environment
  # the script leaves it.
  def connection_of(environment)
    flag = flag_of(environment)
    variables = environment.merge('CONNEXION_APPLICATIVE_BASE_DE_DONNEES' => (flag unless flag == 'absent'))

    with_environment(variables.merge('MOT_DE_PASSE_BASE_DE_DONNEES' => 'secret_proprietaire')) do
      configuration = YAML.safe_load(ERB.new(Rails.root.join('config/database.yml').read).result, aliases: true)
      configuration.fetch('production').values_at('username', 'password').join('/')
    end
  end

  it 'raises the flag when the two variables of the role are there' do
    expect(flag_of(application)).to eq('1')
  end

  it 'raises nothing when the two are empty, the dispositif being optional' do
    expect(flag_of({})).to eq('absent')
  end

  # Fail closed, and loudly elsewhere: the process keeps a working pair of
  # credentials rather than half of one, and `Settings.application_database_role`
  # refuses to let the server boot on a configuration only half filled in.
  %w[UTILISATEUR_APPLICATIF_BASE_DE_DONNEES MOT_DE_PASSE_APPLICATIF_BASE_DE_DONNEES].each do |alone|
    it "raises nothing when #{alone} is alone" do
      expect(flag_of(alone => application.fetch(alone))).to eq('absent')
    end
  end

  # CA15, as far as no stack is needed: the role `web` and `worker` connect
  # with, and the owner everything else does.
  describe 'config/database.yml' do
    it 'names the restricted role under the flag' do
      expect(connection_of(application)).to eq('applicatif/secret_applicatif')
    end

    it 'names the owner without it, whatever half of the role is declared' do
      expect(connection_of({})).to eq('oots_france/secret_proprietaire')
      expect(connection_of(application.except('MOT_DE_PASSE_APPLICATIF_BASE_DE_DONNEES')))
        .to eq('oots_france/secret_proprietaire')
    end
  end
end
