require 'fileutils'
require 'open3'
require 'tmpdir'

# A throwaway server checkout for the scripts that drive the stack: the scripts
# copied under scripts/, the .env* they read, and a fake `docker` first on the
# PATH, beside a `curl` the application always answers 200 to. The fake records
# every call, one per line, and after a build the image target it was asked
# for; it answers the questions the scripts ask of the databases from FAKE_*
# variables, and runs locally what a script hands to `docker compose run …
# web`, the checkout being mounted there. The tree names PostgreSQL 19 and the
# volume holds a cluster of the same version, unless FAKE_TREE_VERSION and
# FAKE_CLUSTER_VERSION say otherwise — the latter empty for a fresh volume —,
# and of the tree's version once a switchover has moved the old one aside.
module ServerScriptSandbox
  REPOSITORY = File.expand_path('../..', __dir__)

  FAKE_DOCKER = <<~'SH'.freeze
    #!/bin/sh
    printf '%s\n' "$*" >> "$FAKE_LOG"
    case "$*" in
      *'config --images'*)
        echo oots-france-app-spec
        [ -z "${FAKE_TREE_VERSION-19}" ] || echo "postgres:${FAKE_TREE_VERSION-19}-alpine" ;;
      *'compose config') echo 'name: spec' ;;
      *'for f in'*PG_VERSION*)
        [ -z "$FAKE_UNREADABLE_VOLUME" ] || exit 1
        [ ! -f "$FAKE_LOG.bascule" ] || { echo "${FAKE_TREE_VERSION-19}"; exit 0; }
        [ -z "${FAKE_CLUSTER_VERSION-19}" ] || printf '%s\n' ${FAKE_CLUSTER_VERSION-19} ;;
      *"-c mv '"*montee*docker*)
        [ -z "$FAKE_SIGNAL_DURING_SWITCH" ] || kill -"$FAKE_SIGNAL_DURING_SWITCH" "$PPID" ;;
      *"-c mv '"*avant-montee*)
        [ -z "$FAKE_SET_ASIDE_FAILS" ] || exit 1
        touch "$FAKE_LOG.bascule" ;;
      *'[ -e '*avant-montee*) [ -n "$FAKE_COPY_EXISTS" ] && echo presente || echo absente ;;
      *'inspect --format'*) echo "PG_MAJOR=$FAKE_CONTAINER_MAJOR" ;;
      *query_to_xml*)
        [ -z "$FAKE_COUNT_FAILS" ] || exit 1
        case "$*" in
          *'-h postgres'*) printf '%s\n' "${FAKE_ROWS_BEFORE:-public.audit_events 3}" ;;
          *) printf '%s\n' "${FAKE_ROWS_AFTER:-${FAKE_ROWS_BEFORE:-public.audit_events 3}}" ;;
        esac ;;
      *to_regclass*) [ -n "$FAKE_NO_SCHEMA" ] && echo f || echo t ;;
      *' -q -1 -d '*) [ -z "$FAKE_LOAD_FAILS" ] || exit 1 ;;
      *'compose build'*) echo "IMAGE_TARGET=${IMAGE_TARGET:-}" >> "$FAKE_LOG" ;;
      *'image inspect'*) [ -z "$FAKE_NO_IMAGE" ] || exit 1 ;;
      *'compose ps --all --quiet '*)
        eval "service=\${$#}"
        case " $FAKE_RUNNING " in *" $service "*) echo conteneur ;; esac ;;
      *'compose ps '*) [ -z "$FAKE_RUNNING" ] || printf '%s\n' $FAKE_RUNNING ;;
      *pg_isready* | *'mysqladmin ping'*) exit 0 ;;
      *'rm -f '*-postgres-montee)
        [ -z "$FAKE_SIGNAL_DURING_CLEANUP" ] || ! grep -q pg_dump "$FAKE_LOG" \
          || kill -"$FAKE_SIGNAL_DURING_CLEANUP" "$PPID" ;;
      *pg_dump*)
        [ -z "$FAKE_SIGNAL_DURING_EXPORT" ] || kill -"$FAKE_SIGNAL_DURING_EXPORT" "$PPID"
        echo 'CREATE TABLE audit_events ();'
        [ -n "$FAKE_DUMP_TRUNCATED" ] || printf '%s\n' '-- PostgreSQL database dump complete' '--' '' '\unrestrict cle' '' ;;
      *mysqldump*)
        echo 'CREATE DATABASE domibus;'
        [ -n "$FAKE_GATEWAY_DUMP_TRUNCATED" ] || echo '-- Dump completed on 2026-12-04' ;;
      *pg_database*) [ -z "$FAKE_DATABASE_EXISTS" ] || echo 1 ;;
      *pg_tables*) echo "${FAKE_TABLES:-0}" ;;
      *schema_migrations*)
        case "$*" in
          *'-h postgres'*) printf '%s\n' $FAKE_MIGRATIONS ;;
          *) printf '%s\n' ${FAKE_MIGRATIONS_AFTER-$FAKE_MIGRATIONS} ;;
        esac ;;
      *db:privileges*) [ -z "$FAKE_PRIVILEGES_FAIL" ] || exit 1 ;;
      *db:prepare*) [ -z "$FAKE_PREPARE_FAILS" ] || exit 1 ;;
      *db:migrate:status*)
        [ -z "$FAKE_UNREADABLE_STATUS" ] || exit 1
        [ -z "$FAKE_PENDING" ] || echo "   down    $FAKE_PENDING  Essai"
        [ -z "$FAKE_NO_FILE" ] || echo "   up     $FAKE_NO_FILE  ********** NO FILE **********" ;;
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
      'FAKE_LOG' => path('docker.log')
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
