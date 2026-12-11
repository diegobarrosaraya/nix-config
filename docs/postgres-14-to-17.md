# PostgreSQL 14 to 17 on cobalto

nixpkgs removed PostgreSQL 14. cobalto now pins `postgresql_17` in
`parts/nixos/optional/apps/bookorbit.nix`. The data directory depends on the major
version, so 17 starts with an empty cluster in `/var/lib/postgresql/17`. The old
`/var/lib/postgresql/14` stays untouched, so you can go back until you delete it.
`pg_upgrade` is not possible, because the 14 binaries are gone. Use the dump.

Diego runs these steps. Agents do not deploy.

## Before the deploy

1. Make a fresh dump: `sudo systemctl start postgresqlBackup.service`
2. Check it: `sudo ls -l /var/backup/postgresql/` and `sudo zcat /var/backup/postgresql/all.sql.gz | tail -3`.
   The last line must be `PostgreSQL database dump complete`.
3. Copy the dump off the host: `scp cobalto:/var/backup/postgresql/all.sql.gz ~/`
   (needs read access: use `sudo cp` to a readable path first).

## Deploy

1. Run `deploy .#cobalto`.
2. bookorbit may fail or start with an empty database. That is expected.

## Restore

1. `sudo systemctl stop bookorbit`
2. `sudo -u postgres psql -c 'DROP DATABASE IF EXISTS bookorbit;'`
3. `sudo zcat /var/backup/postgresql/all.sql.gz | sudo -u postgres psql -v ON_ERROR_STOP=0 postgres`
   Errors such as `role "postgres" already exists` are harmless.
4. `sudo systemctl start bookorbit`
5. Open bookorbit and check that your library and users are there.

## Roll back

You cannot go back to 14 on the new nixpkgs. If the restore fails, fix forward from
the dump. Roll back the whole host with `nixos-rebuild switch --rollback` if needed.
The old data stays in `/var/lib/postgresql/14`, and the previous generation still
runs it.

## Clean up

After one week without problems: `sudo rm -r /var/lib/postgresql/14`.
