#!/bin/sh
# Counts the pull requests merged on origin/main since the last pass of each
# periodic review, and says which ones are due. Read by orchestrateur at the
# start of each run; what to do with a due pass is in revue-periodique.md.
#
# The anchor is the "Commit :" line an audit writes in its header: the
# origin/main the pass read. An audit without it falls back on midnight of the
# date in its name, which counts a few merges too many — a pass then comes a
# little early, never late. Modification times are not used: audits get edited
# after the fact.
set -eu

SEUIL=20

racine=$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")
audits=${REPERTOIRE_AUDITS:-$racine/.claude/audits}
git -C "$racine" fetch -q origin main

dernier_audit() {
  for motif in "$@"; do
    ls "$audits"/$motif 2>/dev/null || true
  done | sort | tail -1
}

compter() {
  nom=$1
  audit=$2
  if [ -z "$audit" ]; then
    printf '%-13s aucune passe dans %s : due\n' "$nom" "$audits"
    return
  fi
  commit=$(sed -n 's/^Commit : \([0-9a-f]\{7,40\}\).*/\1/p' "$audit" | head -1)
  if [ -n "$commit" ] && git -C "$racine" cat-file -e "$commit^{commit}" 2>/dev/null; then
    depuis="commit $commit"
    n=$(git -C "$racine" rev-list --first-parent --merges --format=%s "$commit..origin/main" | grep -c '^Merge pull request' || true)
  else
    jour=$(basename "$audit" | cut -c1-10)
    depuis="$jour 00:00, l'audit n'a pas de ligne Commit"
    n=$(git -C "$racine" rev-list --first-parent --merges --format=%s --since="${jour}T00:00" origin/main | grep -c '^Merge pull request' || true)
  fi
  if [ "$n" -ge "$SEUIL" ]; then verdict=due; else verdict="pas due"; fi
  printf '%-13s %3s PR depuis %s (%s) : %s\n' "$nom" "$n" "$(basename "$audit")" "$depuis" "$verdict"
}

# The harness pass that counts is the retrospective one, AAAA-MM-JJ-harnais.md;
# until one exists, the latest pass on a request stands in.
harnais=$(dernier_audit '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-harnais.md')
[ -n "$harnais" ] || harnais=$(dernier_audit '*-harnais*.md')
compter harnais "$harnais"
compter architecture "$(dernier_audit '*-revue-architecture.md' '*-revue-globale.md')"
