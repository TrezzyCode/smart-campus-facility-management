# Security and configuration

Use a separate Supabase/Firebase project for each deployment. Do not place real
passwords, environment files, service-role keys, service-account JSON, private
signing keys, access tokens or database exports in version control.

The mobile app requires only a client publishable key and project URL supplied
through an ignored local configuration. Such client identifiers are not server
credentials and must be protected by Row Level Security and backend authorization.
Firebase Android client configuration is also kept local. Server credentials belong
in Supabase Edge Function Secrets; scheduled push authentication belongs in Vault.

Do not disable RLS or replace protected RPCs with client-side permissions. Confirm
course ownership, private conversation membership and maintenance/booking ownership
when changing database policies. Use fictional data for screenshots and automated tests.

Before publishing a repository, scan both its current tree and all reachable Git
history/tags. Removing a file from the latest commit does not remove old copies.
Rotate any privileged credential that has been exposed. Private releases, artifacts,
forks and clones require separate consideration; a source-tree scan cannot inspect them.

Report suspected security defects privately to the repository maintainers and avoid
posting credential values or real student records in public discussions.
