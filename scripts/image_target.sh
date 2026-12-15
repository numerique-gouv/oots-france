# Sourced, never run, by the scripts that build the application's image: a
# server — `RAILS_ENV=production` in `.env.oots`, which `scripts/setup_server.sh`
# alone writes — gets the stage without browser nor compiler, any other
# installation the workstation's. Read from `.env.oots` rather than asked, so
# that a server already installed gets it on its next `make update` with
# nothing added to its `.env`.
if grep -qs '^RAILS_ENV=production' .env.oots; then
  export IMAGE_TARGET=production
fi
