require Rails.root.join('spec/support/french_declaration_answers')

# Kept out of `World`: its `refusal` would shadow the one
# `incoming_request_steps.rb` defines.
FRENCH_DECLARATION_ANSWERS = Object.new.extend(FrenchDeclarationAnswers).freeze
