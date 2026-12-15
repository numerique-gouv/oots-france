require 'fileutils'
require 'open3'
require 'tmpdir'

# A throwaway server checkout for the scripts that drive the stack: the scripts
# copied under scripts/, the .env* they read, and a fake `docker` first on the
# PATH, beside a `curl` the application always answers 200 to. The fake records
# every call, one per line, and after a build the image target it was asked
# for; it answers the questions the scripts ask of the databases from FAUX_*
# variables, and runs locally what a script hands to `docker compose run …
# web`, the checkout being mounted there. The tree names PostgreSQL 19 and the
# volume holds a cluster of the same version, unless FAUX_VERSION_ARBRE and
# FAUX_VERSION_CLUSTER say otherwise — the latter empty for a fresh volume —,
# and of the tree's version once a switchover has moved the old one aside.
module ServerScriptSandbox
  REPOSITORY = File.expand_path('../..', __dir__)

  FAKE_DOCKER = <<~'SH'.freeze
    #!/bin/sh
    printf '%s\n' "$*" >> "$FAUX_JOURNAL"
    case "$*" in
      *'config --images'*)
        echo oots-france-app-spec
        [ -z "${FAUX_VERSION_ARBRE-19}" ] || echo "postgres:${FAUX_VERSION_ARBRE-19}-alpine" ;;
      *'compose config') echo 'name: spec' ;;
      *'for f in'*PG_VERSION*)
        [ -z "$FAUX_VOLUME_ILLISIBLE" ] || exit 1
        [ ! -f "$FAUX_JOURNAL.bascule" ] || { echo "${FAUX_VERSION_ARBRE-19}"; exit 0; }
        [ -z "${FAUX_VERSION_CLUSTER-19}" ] || printf '%s\n' ${FAUX_VERSION_CLUSTER-19} ;;
      *"-c mv '"*montee*docker*)
        [ -z "$FAUX_SIGNAL_PENDANT_BASCULE" ] || kill -"$FAUX_SIGNAL_PENDANT_BASCULE" "$PPID" ;;
      *"-c mv '"*avant-montee*)
        [ -z "$FAUX_ECART_ECHOUE" ] || exit 1
        touch "$FAUX_JOURNAL.bascule" ;;
      *'[ -e '*avant-montee*) [ -n "$FAUX_COPIE_EXISTE" ] && echo presente || echo absente ;;
      *'inspect --format'*) echo "PG_MAJOR=$FAUX_MAJEUR_CONTENEUR" ;;
      *query_to_xml*)
        [ -z "$FAUX_COMPTAGE_ECHOUE" ] || exit 1
        case "$*" in
          *'-h postgres'*) printf '%s\n' "${FAUX_LIGNES_AVANT:-public.audit_events 3}" ;;
          *) printf '%s\n' "${FAUX_LIGNES_APRES:-${FAUX_LIGNES_AVANT:-public.audit_events 3}}" ;;
        esac ;;
      *to_regclass*) [ -n "$FAUX_SANS_SCHEMA" ] && echo f || echo t ;;
      *' -q -1 -d '*) [ -z "$FAUX_CHARGEMENT_ECHOUE" ] || exit 1 ;;
      *'compose build'*) echo "IMAGE_TARGET=${IMAGE_TARGET:-}" >> "$FAUX_JOURNAL" ;;
      *'image inspect'*) [ -z "$FAUX_SANS_IMAGE" ] || exit 1 ;;
      *'compose ps --all --quiet '*)
        eval "service=\${$#}"
        case " $FAUX_EN_ROUTE " in *" $service "*) echo conteneur ;; esac ;;
      *'compose ps '*) [ -z "$FAUX_EN_ROUTE" ] || printf '%s\n' $FAUX_EN_ROUTE ;;
      *pg_isready* | *'mysqladmin ping'*) exit 0 ;;
      *'rm -f '*-postgres-montee)
        [ -z "$FAUX_SIGNAL_PENDANT_NETTOYAGE" ] || ! grep -q pg_dump "$FAUX_JOURNAL" \
          || kill -"$FAUX_SIGNAL_PENDANT_NETTOYAGE" "$PPID" ;;
      *pg_dump*)
        [ -z "$FAUX_SIGNAL_PENDANT_EXPORT" ] || kill -"$FAUX_SIGNAL_PENDANT_EXPORT" "$PPID"
        echo 'CREATE TABLE audit_events ();'
        [ -n "$FAUX_DUMP_TRONQUE" ] || printf '%s\n' '-- PostgreSQL database dump complete' '--' '' '\unrestrict cle' '' ;;
      *mysqldump*)
        echo 'CREATE DATABASE domibus;'
        [ -n "$FAUX_DUMP_PASSERELLE_TRONQUE" ] || echo '-- Dump completed on 2026-12-04' ;;
      *pg_database*) [ -z "$FAUX_BASE_EXISTE" ] || echo 1 ;;
      *pg_tables*) echo "${FAUX_TABLES:-0}" ;;
      *schema_migrations*)
        case "$*" in
          *'-h postgres'*) printf '%s\n' $FAUX_MIGRATIONS ;;
          *) printf '%s\n' ${FAUX_MIGRATIONS_APRES-$FAUX_MIGRATIONS} ;;
        esac ;;
      *db:privileges*) [ -z "$FAUX_PRIVILEGES_ECHOUE" ] || exit 1 ;;
      *db:prepare*) [ -z "$FAUX_PREPARE_ECHOUE" ] || exit 1 ;;
      *db:migrate:status*)
        [ -z "$FAUX_STATUT_ILLISIBLE" ] || exit 1
        [ -z "$FAUX_EN_ATTENTE" ] || echo "   down    $FAUX_EN_ATTENTE  Essai"
        [ -z "$FAUX_SANS_FICHIER" ] || echo "   up     $FAUX_SANS_FICHIER  ********** NO FILE **********" ;;
      *'run --rm --no-deps -T '*'web '*)
        shift; while [ "$1" != web ]; do shift; done; shift
        exec "$@" ;;
    esac
    exit 0
  SH

  attr_reader :checkout

  def self.included(group)
    group.around do |example|
      Dir.mktmpdir('server-script-spec') do |directory|
        @checkout = directory
        install_checkout
        example.run
      end
    end
  end

  def run_script(script, *, **variables)
    environment = variables.transform_keys(&:to_s).merge(
      'PATH' => "#{path('bin')}:#{ENV.fetch('PATH')}",
      'FAUX_JOURNAL' => path('docker.log')
    )
    Open3.capture2e(environment, 'sh', path('scripts', script), *, chdir: checkout)
  end

  def docker_calls
    File.exist?(path('docker.log')) ? File.readlines(path('docker.log'), chomp: true) : []
  end

  def path(*parts)
    File.join(checkout, *parts)
  end

  def write(relative, content)
    FileUtils.mkdir_p(File.dirname(path(relative)))
    File.write(path(relative), content)
  end

  private

  def install_checkout
    install_scripts
    write('bin/docker', FAKE_DOCKER)
    write('bin/curl', "#!/bin/sh\necho 200\n")
    FileUtils.chmod(0o755, [path('bin', 'docker'), path('bin', 'curl')])
    write('.env', "PORT_OOTS_FRANCE=3000 # port\nMYSQL_ROOT_PASSWORD=root_ci\n")
    write('.env.oots', "OOTS_FRANCE_URL=http://localhost:3000\n")
    write('domibus/.configured', '')
    write('domibus/keystores/gateway_keystore.p12', 'clé')
  end

  def install_scripts
    FileUtils.mkdir_p(path('scripts', 'ci'))
    %w[backup_server.sh restore_server.sh rollback_server.sh update_server.sh image_target.sh
       postgres_versions.sh start_postgres.sh upgrade_postgres.sh].each do |script|
      FileUtils.cp(File.join(REPOSITORY, 'scripts', script), path('scripts'))
    end
    FileUtils.cp(Dir[File.join(REPOSITORY, 'scripts', 'ci', 'wait_for_*.sh')], path('scripts', 'ci'))
  end
end
