# Supabase

`migrations/` holds the schema ladder: every change is a file named
`<version>_<name>.sql`, and the version is the whole identity of the migration.
The CLI records applied versions in `supabase_migrations.schema_migrations` and
never looks at the filename again. Two files on the same version means one of
them is never applied and never recorded, which is why the planned-minutes
migration moved from `20261225000000` to `20261225000001` (#138).

This file lives here, not inside `migrations/`, on purpose: the CLI scans that
directory for `<timestamp>_name.sql` files and prints
`Skipping migration README.md...` on every run when a document sits in it. The
log of the job that writes to the live database is the last place that should
carry a permanent warning.

## The one-time baseline

This project's schema was applied by hand, so its history table was empty and a
first `db push` would have replayed the entire ladder. The ladder is
replay-safe (every statement is `if not exists`, `drop ... if exists`, or a
backfill scoped to rows that have no value yet), but the history was baselined
anyway so that a push only ever applies what is new:

```bash
export SUPABASE_ACCESS_TOKEN=...        # Account -> Access Tokens
supabase link --project-ref <REF>       # prompts for the database password
supabase migration repair --status applied 20261223000000
supabase migration repair --status applied 20261224000000
supabase migration repair --status applied 20261224010000
supabase migration repair --status applied 20261225000000
supabase migration repair --status applied 20261225000001
supabase migration repair --status applied 20261225010000
supabase migration repair --status applied 20261226000000
supabase migration repair --status applied 20261227000000
supabase migration list --remote        # every version applied on both sides
```

That baseline was run on 2026-12-25 and verified: the remote list carries all
eight versions and `db push --dry-run` reports the remote database up to date.
New migrations after that are applied by
`.github/workflows/supabase-migrations.yml` on the next push to `main`, not by
hand.

## The workflow's secrets

All three live in **Settings -> Secrets and variables -> Actions**. None of them
belongs in the repository or in a message.

| name | what it is | where it comes from |
| --- | --- | --- |
| `SUPABASE_ACCESS_TOKEN` | personal access token for the CLI | Supabase dashboard -> Account -> Access Tokens |
| `SUPABASE_DB_PASSWORD` | the project's database password | Project Settings -> Database (reset there if lost) |
| `SUPABASE_PROJECT_REF` | the project reference id | Project Settings -> General -> Reference ID |

## What the workflow refuses to do

- It does not run on pull requests.
- It logs `supabase migration list --remote` and `supabase db push --remote --dry-run`
  before it changes anything.
- It fails, rather than pushes, when a pending migration contains
  `drop table`, `drop column`, `truncate` or `delete from`.
- It fails when it cannot match a version the dry run named to a file, and when
  the dry run produced no recognised status line. The dry run step records its
  verdict - a list of pending versions, or an up-to-date marker - and the guard
  refuses to run without one, so a guard that cannot check stops the job
  instead of passing quietly.
