# Pin npm packages by running ./bin/importmap

pin "application"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers"

# The page of the request card, framed in a portal's page: its own entry point,
# which registers the demonstration's card controllers under their names, the
# card's variants in their place.
pin "card"
pin_all_from "app/javascript/card", under: "card"
