require 'rails_helper'

# The fake `docker` of the other specs only matches the text of the volume
# reading: here it runs, against a directory laid out like the volume.
RSpec.describe 'scripts/postgres_versions.sh, the reading of the volume' do
  let(:reading) do
    source = Rails.root.join('scripts/postgres_versions.sh').read
    source[/--entrypoint sh postgres -c '([^']+)'/, 1]
  end

  def read(layout)
    Dir.mktmpdir do |volume|
      layout.each do |version, content|
        FileUtils.mkdir_p(File.join(volume, version, 'docker'))
        File.write(File.join(volume, version, 'docker', 'PG_VERSION'), content) if content
      end
      run_reading(volume)
    end
  end

  def run_reading(volume)
    Open3.capture2e('sh', '-c', reading.gsub('/var/lib/postgresql', volume))
  end

  it 'rend la version du cluster que le volume porte' do
    output, status = read('18' => "18\n")

    expect(status).to be_success
    expect(output).to eq("18\n")
  end

  it 'ne rend rien pour un volume neuf, ni pour le répertoire vide qu’une image refusée laisse' do
    output, status = read('19' => nil)

    expect(status).to be_success
    expect(output).to be_empty
  end

  it 'rend les deux versions d’un volume qui porte deux clusters' do
    output, = read('18' => "18\n", '19' => "19\n")

    expect(output.split).to eq(%w[18 19])
  end

  it 'échoue sur un PG_VERSION illisible plutôt que de le taire' do
    Dir.mktmpdir do |volume|
      FileUtils.mkdir_p(File.join(volume, '18', 'docker', 'PG_VERSION'))
      _, failed = run_reading(volume)
      expect(failed).not_to be_success
    end
  end
end
