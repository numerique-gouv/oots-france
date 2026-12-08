require 'rails_helper'

# Dependabot raises the image of docker-compose.yml alone: without this, CI
# would go on proving a version the servers no longer run.
RSpec.describe 'the image of postgres' do
  def image(file, *keys)
    YAML.load_file(Rails.root.join(file), aliases: true).dig(*keys)
  end

  it 'is the same in docker-compose.yml and in the services of tests.yml' do
    composition = image('docker-compose.yml', 'services', 'postgres', 'image')
    workflow = image('.github/workflows/tests.yml', 'jobs', 'rspec', 'services', 'postgres', 'image')

    expect(workflow).to eq(composition),
      "docker-compose.yml nomme #{composition}, .github/workflows/tests.yml nomme #{workflow} : les aligner."
  end
end
