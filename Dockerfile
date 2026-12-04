# The version is pinned to an exact patch, and must stay in step with
# `.ruby-version` and the `ruby-version` of the workflows. A floating
# `ruby:4.0` would let a cached image drift far behind continuous integration,
# and the symptom would be a local `make e2e` failing on a Ruby the workflow
# never exercises. After any bump here: `docker compose build --pull web`.
#
# `build` compiles the gems and is never run; `runtime` carries them with their
# runtime libraries, and neither compiler nor browser. On it, `production` is
# what a server runs, and `development` adds the browser the `@javascript`
# scenarios drive, before the sources so that an edit does not fetch it again.
# `development` comes last, so that a build naming no target — `e2e.yml` builds so —
# produces a workstation's image; `docker-compose.yml` names the target through
# `CIBLE_IMAGE`, which the server scripts set to `production`.
FROM ruby:4.0.10-slim AS build

# `libpq-dev` for `pg`'s native extension, `libyaml-dev` for Psych,
# `build-essential` to compile native gems, `git` because Bundler needs it as
# soon as a gem comes from a repository.
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y \
      build-essential git libpq-dev libyaml-dev pkg-config && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /usr/src/app

# The gems install outside `/usr/src/app`, at the image's default location: the
# compose stack mounts the repository onto that directory, and gems installed
# underneath would be masked by the mount. Every group is installed, the
# development ones included: `make assets` runs on a server.
COPY Gemfile Gemfile.lock ./
RUN bundle install

FROM ruby:4.0.10-slim AS runtime

# The runtime halves of the libraries `build` compiled against, and `git` for
# Bundler as above.
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y \
      git libpq5 libyaml-0-2 && \
    rm -rf /var/lib/apt/lists/*

# The account the processes run under. `docker-compose.yml` replaces its uid
# with that of whoever starts the stack (`UTILISATEUR_CONTENEURS`), so that what
# the stack writes into the mounted repository stays theirs; an arbitrary uid
# has no home, hence `HOME` on a directory any uid may write — Bundler, RuboCop
# and Chromium keep their caches there.
RUN useradd --uid 1000 --user-group --no-create-home --home-dir /tmp app
ENV HOME=/tmp

WORKDIR /usr/src/app

COPY --from=build /usr/local/bundle /usr/local/bundle

# Rails' own default, and what this image serves when nothing overrides it.
# `docker-compose.yml` does override it: the port `web` listens on is
# `PORT_OOTS_FRANCE`, so that one address serves the host's browser and the
# container network alike.
EXPOSE 3000
USER app
CMD ["bundle", "exec", "rails", "server", "-b", "0.0.0.0"]

FROM runtime AS production

COPY . /usr/src/app

FROM runtime AS development

# The scenarios tagged `@javascript` drive a real browser, and they belong to
# the Cucumber profile everyone plays: the browser has therefore to be reachable
# from inside this container, one installed on a workstation settling nothing for
# a fresh clone. `docs/test_e2e.md` situates them, the README names the command.
#
# `fonts-liberation` because it is the only font the image would otherwise
# carry none of: `chromium` depends on `libfontconfig1` and on no font package
# at all. Capybara reads what a page shows through `innerText`, which is laid
# out, so the browser is never asked to lay text out with nothing to lay it out
# with.
USER root
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y chromium fonts-liberation && \
    rm -rf /var/lib/apt/lists/*
USER app

COPY . /usr/src/app
