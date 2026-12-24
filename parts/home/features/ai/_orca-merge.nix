# Script that merges per-agent command and environment settings into Orca's
# settings (agentCmdOverrides, agentDefaultEnv). Other keys stay as Orca wrote them.
# Usage: <script> <profile-state.db>
# Orca 1.4.312 keeps settings as one JSON row (domain 'settings') in
# profile_state_documents. Each write sets content_hash = sha256(payload) and bumps
# the profile revision in profile_state_meta; the row gets the new revision.
# This layout comes from reading Orca 1.4.312's profile-state writer.
{ pkgs, lib, agents }:
let
  desired = {
    agentCmdOverrides = lib.mapAttrs (_: a: a.command) (lib.filterAttrs (_: a: a.command != null) agents);
    agentDefaultEnv = lib.filterAttrs (_: e: e != { }) (lib.mapAttrs (_: a: a.env) agents);
  };
  sqlite = "${pkgs.sqlite}/bin/sqlite3";
in
pkgs.writeShellScript "orca-config-merge" ''
  set -eu
  db=$1
  if [ ! -f "$db" ]; then
    echo "orca-config: $db not found, start Orca once, close it, then switch again" >&2
    exit 0
  fi
  # Orca and orca-server cache the row in memory and reject a revision they did not write.
  # They open the file only while reading or writing it, so fuser misses them: look for the
  # processes. The terminal daemon (daemon-entry.js) and Chromium helpers (--type=) outlive
  # the app and do not hold the row, so they do not count.
  if ${pkgs.procps}/bin/pgrep -af 'orca-ide' | ${pkgs.gnugrep}/bin/grep -qv -e '--type=' -e 'daemon-entry.js'; then
    echo "orca-config: $db is in use, close Orca and orca-server, then switch again" >&2
    exit 0
  fi
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  ${sqlite} "$db" "SELECT payload FROM profile_state_documents WHERE domain = 'settings'" > "$tmp/old"
  if [ ! -s "$tmp/old" ]; then
    echo "orca-config: no settings row in $db, skipping" >&2
    exit 0
  fi
  ${pkgs.jq}/bin/jq -cj --argjson d ${lib.escapeShellArg (builtins.toJSON desired)} '
    .agentCmdOverrides = ((.agentCmdOverrides // {}) + $d.agentCmdOverrides)
    | .agentDefaultEnv = ((.agentDefaultEnv // {}) * $d.agentDefaultEnv)
  ' "$tmp/old" > "$tmp/new"
  # Compare as JSON: Orca's key order and spacing differ from jq's.
  if ${pkgs.jq}/bin/jq -e --slurpfile n "$tmp/new" '. == $n[0]' "$tmp/old" >/dev/null; then
    exit 0
  fi
  ${sqlite} "$db" ".backup '$db.hm-backup'"
  hash=$(sha256sum "$tmp/new" | cut -d' ' -f1)
  now=$(date +%s%3N)
  ${sqlite} -bail "$db" <<SQL
  BEGIN IMMEDIATE;
  UPDATE profile_state_meta SET value = CAST(CAST(value AS INTEGER) + 1 AS TEXT) WHERE key = 'revision';
  UPDATE profile_state_documents
    SET payload = CAST(readfile('$tmp/new') AS TEXT),
        revision = (SELECT CAST(value AS INTEGER) FROM profile_state_meta WHERE key = 'revision'),
        updated_at = $now,
        content_hash = '$hash'
    WHERE domain = 'settings';
  COMMIT;
  SQL
  echo "orca-config: updated agent settings in $db (backup: $db.hm-backup)"
''
