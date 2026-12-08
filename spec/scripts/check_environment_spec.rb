require 'rails_helper'
require 'open3'

# The script is exercised as it ships, in a directory of its own holding the
# templates of the repository and the files an installation would have written
# from them, then edited by each example.
RSpec.describe 'scripts/check_environment.sh' do
  let(:root) { Pathname(File.expand_path('../..', __dir__)) }

  def verdict_with(appended: {}, removed: [])
    Dir.mktmpdir do |directory|
      directory = Pathname(directory)
      root.glob('.env*.template').each { |template| install(template, directory, removed) }
      appended.each { |file, lines| directory.join(file).open('a') { |installed| installed.write(lines) } }

      Open3.capture3('sh', install_script(directory).to_s)
    end
  end

  def install_script(directory)
    directory.join('scripts').mkpath
    FileUtils.cp(root.join('scripts/check_environment.sh'), directory.join('scripts'))
    directory.join('scripts/check_environment.sh')
  end

  def install(template, directory, removed)
    FileUtils.cp(template, directory)
    kept = template.readlines.select { |line| line.match?(/\A[A-Z_]/) && removed.none? { |name| line.start_with?("#{name}=") } }
    directory.join(template.basename.to_s.delete_suffix('.template')).write(kept.join)
  end

  def first_variable_of(template)
    root.join(template).readlines.filter_map { |line| line[/\A([A-Z_][A-Z_0-9]*)=/, 1] }.first
  end

  it 'passe sans rien signaler sur des fichiers conformes à leurs templates' do
    output, warnings, status = verdict_with

    expect(status).to be_success, warnings
    expect(output).to include('✓ Tout ce que les templates déclarent est présent')
    expect(warnings).to be_empty
  end

  # CA1.
  it 'nomme la variable que le template ne déclare plus, sans échouer' do
    _output, warnings, status = verdict_with(appended: { '.env.oots' => "VARIABLE_RETIREE=1\n" })

    expect(status).to be_success, warnings
    expect(warnings).to include('Variables que .env.oots porte et que .env.oots.template ne déclare pas : VARIABLE_RETIREE',
      'Supprimer ces lignes')
  end

  # CA2.
  it 'échoue toujours sur une variable manquante, avec une variable en trop' do
    missing = first_variable_of('.env.oots.template')
    _output, warnings, status = verdict_with(appended: { '.env.oots' => "VARIABLE_RETIREE=1\n" }, removed: [missing])

    expect(status).not_to be_success
    expect(warnings).to include("Variables déclarées par .env.oots.template et absentes de .env.oots : #{missing}",
      'Variables que .env.oots porte et que .env.oots.template ne déclare pas : VARIABLE_RETIREE')
  end

  it 'échoue toujours sur une variable manquante, sans variable en trop' do
    missing = first_variable_of('.env.oots.template')
    _output, warnings, status = verdict_with(removed: [missing])

    expect(status).not_to be_success
    expect(warnings).not_to include('ne déclare pas')
  end

  # RG4.
  it 'ne signale ni les lignes vides ni les commentaires' do
    _output, warnings, status = verdict_with(appended: { '.env.oots' => "\n# un commentaire\n# ANCIENNE=1\n   \n" })

    expect(status).to be_success, warnings
    expect(warnings).to be_empty
  end

  it 'laisse à .env.oots le RAILS_ENV et le SECRET_KEY_BASE d’un serveur, que son template tait à dessein' do
    _output, warnings, status = verdict_with(appended: { '.env.oots' => "RAILS_ENV=production\nSECRET_KEY_BASE=abc\n" })

    expect(status).to be_success, warnings
    expect(warnings).to be_empty
  end

  it 'les signale partout ailleurs' do
    _output, warnings, _status = verdict_with(appended: { '.env.domibus' => "RAILS_ENV=production\nSECRET_KEY_BASE=abc\n" })

    expect(warnings).to include('Variables que .env.domibus porte et que .env.domibus.template ne déclare pas : RAILS_ENV SECRET_KEY_BASE')
  end
end
