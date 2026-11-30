namespace :declaration do
  describe = lambda do |entry|
    "#{entry.class.name.demodulize} #{Array(entry.key).join(' ')}"
  end

  report = lambda do |missing|
    "#{[missing.kind, Array(missing.key).join(' ').presence, missing.element].compact.join(' / ')} (#{missing.rule})"
  end

  fail_on = lambda do |outcome|
    next if outcome.success?

    abort [I18n.t("interactors.failures.#{outcome.error[:key]}"), *outcome.error[:errors]].join(' : ')
  end

  desc 'Initialise la déclaration française en base depuis ce que les annuaires publient pour la France'
  task initialize: :environment do
    outcome = DeclarationKeeping::Initialize.call
    fail_on.call(outcome)

    puts Declaration.kept? ? 'Déclaration française initialisée depuis les annuaires.' : 'Les annuaires ne publient rien pour la France : rien n\'est gardé.'
    if outcome.missing.empty?
      puts 'Rien ne manque à la soumission combinée.'
    else
      puts 'Ce que la soumission combinée exige et que les annuaires ne publient pas :'
      outcome.missing.each { |missing| puts "  - #{report.call(missing)}" }
    end
  end

  desc "Rend l'écart entre la déclaration en base et ce que les annuaires publient pour la France"
  task compare: :environment do
    outcome = DeclarationKeeping::Compare.call
    fail_on.call(outcome)

    difference = outcome.difference
    puts 'Ajouté par une soumission :'
    difference.added.each { |entry| puts "  + #{describe.call(entry)}" }
    puts 'Modifié par une soumission :'
    difference.changed.each do |change|
      puts "  ~ #{describe.call(change.entry)}"
      change.elements.each { |element, (published, declared)| puts "      #{element} : #{published.inspect} → #{declared.inspect}" }
    end
    puts 'Retiré par une soumission :'
    difference.removed.each { |entry| puts "  - #{describe.call(entry)}" }
  end

  desc 'Écrit la soumission LCM combinée de la déclaration en base dans le fichier donné'
  task :submission, %i[file] => :environment do |_task, arguments|
    file = arguments[:file]
    raise ArgumentError, 'Usage : rake "declaration:submission[fichier]"' if file.blank?

    abort 'Aucune déclaration en base : lancer declaration:initialize.' unless Declaration.kept?

    declaration = Declaration.load
    File.write(file, SubmitObjectsRequestBuilder.new(declaration:).render)
    puts "Soumission combinée écrite dans #{file}"
    declaration.missing.each { |missing| warn "  ! #{report.call(missing)}" }
  end
end
