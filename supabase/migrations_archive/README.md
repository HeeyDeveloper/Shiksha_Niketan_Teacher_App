This folder stores legacy Supabase migration files that reuse an existing
migration version prefix from `supabase/migrations`.

Supabase CLI keys migration history off the version prefix before the first
underscore, so multiple top-level files such as `20260302_*.sql` are treated as
the same migration version. That blocks `supabase migration list` and
`supabase db push` from reconciling local history with the linked remote
project.

To keep the active migration history deterministic without deleting any SQL,
only one canonical file per version prefix remains in `supabase/migrations`.
The sibling files with the same version prefix are preserved here unchanged for
reference and recovery.
