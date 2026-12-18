namespace :declaration do
  describe = lambda do |entry|
    "#{entry.class.name.demodulize} #{Array(entry.key).join(' ')}"
  end

  fail_on = lambda do |outcome|
    next if outcome.success?

    abort [I18n.t("interactors.failures.#{outcome.error[:key]}"), *outcome.error[:errors]].join(' : ')
  end

  desc 'Écrit dans le fichier donné la soumission LCM combinée de ce que les annuaires publient pour la France'
  task :submission, %i[file] => :environment do |_task, arguments|
    file = arguments[:file]
    raise ArgumentError, 'Usage : rake "declaration:submission[fichier]"' if file.blank?

    declaration = Directories::FrenchDeclaration.new.read
    File.write(file, SubmitObjectsRequestBuilder.new(declaration:).render)
    puts "Soumission combinée écrite dans #{file}"
    declaration.missing.each { |missing| warn "  ! #{missing}" }
  rescue CommonServicesError => e
    abort "#{I18n.t('interactors.failures.common_services_refused')} : #{e.message}"
  rescue ConfigurationError => e
    abort "#{I18n.t('interactors.failures.invalid_configuration')} : #{e.message}"
  end

  exceptions = lambda do |response|
    Array(response&.exceptions).map do |exception|
      line = "  - #{exception.values_at('type', 'code').compact.join(' ')} : #{exception['message']}"
      exception['detail'] ? "#{line}\n      #{exception['detail']}" : line
    end
  end

  conclude = lambda do |submission, awaited|
    response = awaited.response

    case awaited.outcome
    when :succeeded
      puts "Soumission #{submission.request_id} en succès."
    when :failed
      abort ["Soumission #{submission.request_id} en échec :", *exceptions.call(response)].join("\n")
    when :unreadable
      abort "Réponse illisible à la soumission #{submission.request_id}, reçue sous l'action #{response&.action.inspect} :\n#{response&.content}"
    when :unattributed
      abort "Une réponse reçue sous le service LifecycleManager ne nomme aucune soumission attribuable (requestId #{response.request_id.inspect}, " \
            "statut #{response.status.inspect}) :\n#{[*exceptions.call(response), response.content].join("\n")}"
    when :unanswered
      abort "Aucune réponse à la soumission #{submission.request_id} au terme de #{LcmSubmission::RESPONSE_TIMEOUT.inspect} : " \
            'ni des Common Services, ni rangée par le worker, qui doit tourner pour la recevoir.'
    else
      abort "Soumission #{submission.request_id} close sur l'état #{awaited.outcome.inspect}."
    end
  end

  compare_with_submitted = lambda do |difference|
    next puts 'Les annuaires publient pour la France ce qui a été soumis : rien ne diffère.' if difference.none?

    puts 'Ce que les annuaires publient pour la France diffère de ce qui a été soumis.'
    puts 'Soumis, et que les annuaires ne publient pas :'
    difference.added.each { |entry| puts "  + #{describe.call(entry)}" }
    puts 'Publié autrement que soumis :'
    difference.changed.each do |change|
      puts "  ~ #{describe.call(change.entry)}"
      change.elements.each { |element, (published, declared)| puts "      #{element} : #{published.inspect} → #{declared.inspect}" }
    end
    puts 'Publié, et absent de la soumission :'
    difference.removed.each { |entry| puts "  - #{describe.call(entry)}" }
  end

  desc 'Soumet au LCM ce que les annuaires publient pour la France, attend la réponse, puis relit les annuaires'
  task submit: :environment do
    submitted = DeclarationSubmitting::Submit.call
    fail_on.call(submitted)

    submission = submitted.submission
    abort "Soumission #{submission.request_id} non envoyée, la passerelle a refusé : #{submission.refusal}" if submission.not_sent?

    if submission.unconfirmed?
      puts "La passerelle n'a ni confirmé ni refusé la soumission #{submission.request_id} (#{submission.refusal}) : elle a pu partir, la réponse est attendue."
    else
      puts "Soumission #{submission.request_id} partie (message #{submission.message_id}), en attente de la réponse."
    end
    conclude.call(submission, DeclarationSubmitting::Await.call(submission:))

    reread = DeclarationSubmitting::Reread.call(declaration: submitted.declaration)
    fail_on.call(reread)
    compare_with_submitted.call(reread.difference)
  end
end
