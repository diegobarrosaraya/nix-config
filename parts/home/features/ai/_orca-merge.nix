# Script that merges per-agent command and environment settings into Orca's
# orca-data.json (settings.agentCmdOverrides, settings.agentDefaultEnv). Other
# keys stay as Orca wrote them. Usage: <script> <orca-data.json>
# The key names come from reading Orca 1.4.312, not from a real file.
{ pkgs, lib, agents }:
let
  desired = {
    agentCmdOverrides = lib.mapAttrs (_: a: a.command) (lib.filterAttrs (_: a: a.command != null) agents);
    agentDefaultEnv = lib.filterAttrs (_: e: e != { }) (lib.mapAttrs (_: a: a.env) agents);
  };
in
pkgs.writeShellScript "orca-config-merge" ''
  set -eu
  f=$1
  if [ ! -f "$f" ]; then
    echo "orca-config: $f not found, start Orca once, close it, then switch again" >&2
    exit 0
  fi
  tmp=$(mktemp)
  trap 'rm -f "$tmp"' EXIT
  ${pkgs.jq}/bin/jq --argjson d ${lib.escapeShellArg (builtins.toJSON desired)} '
    .settings = (.settings // {})
    | .settings.agentCmdOverrides = ((.settings.agentCmdOverrides // {}) + $d.agentCmdOverrides)
    | .settings.agentDefaultEnv = ((.settings.agentDefaultEnv // {}) * $d.agentDefaultEnv)
  ' "$f" > "$tmp"
  # Rewrite only on change, in place, so Orca's file keeps its mode.
  if ! cmp -s "$f" "$tmp"; then cat "$tmp" > "$f"; fi
''
