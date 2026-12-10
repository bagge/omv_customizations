# Agent instructions

## Repository scope

Maintain reusable OpenMediaVault customizations here, including module code,
generic configuration examples, installation instructions and tests. The
private Freeside repository owns site-specific architecture, inventory,
operational records and non-secret deployment configuration. Keep production
profiles, local paths and host or disk identifiers there. Use synthetic values
in examples and tests here.

## Implementation and documentation

- Keep modules self-contained under `modules/`. Reuse shared Bash code under
  `lib/shell/` where appropriate. Follow the
  [repository conventions](docs/conventions.md) for literal configuration,
  strict Bash, command arrays, exclusive locks and atomic state updates.
- Keep installation separate from provisioning and activation. Preserve the
  installer's dry-run and staging-root modes and its copy-only behavior.
- Write documentation in English using Markdown, relative links and ISO 8601
  dates (`YYYY-MM-DD`). Update the relevant module examples and runbooks when
  behavior changes. Distinguish design intent, mocked tests, observed behavior
  and unverified assumptions. Report the scope of verification.
- Run `./tools/validate` and `./tests/shell/check.sh` for relevant changes.
  Use mocks, temporary directories and a staging root for local checks.
  Treat deployment guidance as operator instructions that require separate
  authorization to execute.

## Storage and deployment safety

- Fail closed on missing or ambiguous disk identity. Preserve filesystem UUID,
  filesystem type, block ancestry, disk marker and Borg repository ID checks.
  Treat state files as operational metadata.
- Preserve the [security model](docs/security-model.md), including offline
  rotation and independent repository credentials. Keep destructive storage
  operations out of automation. Keep pruning opt-in and review prune previews
  for both disks before enabling it. Default restores to a fresh staging
  directory.
- Require explicit authorization before connecting to or changing a live NAS,
  provisioning storage or repositories, activating systemd units, executing
  service hooks, or running backup, prune, repair or restore against real data.
  For deployment changes, establish a baseline and give the operator
  verification and rollback steps. Treat OMV-generated settings as recovery
  reference material and review compatibility before restoring them.

## Public repository hygiene

- Never commit credentials, private keys, Borg passphrases or key exports,
  active host profiles, unredacted OMV or Docker exports, inventory output,
  logs, packet captures, or private network and host details.
- Use placeholders for paths, IDs and recipient addresses in shipped examples.
  Keep secrets in secure storage outside Git. Review staged and untracked
  files before committing, including generated artifacts and fixture data.
  Ignore rules are an additional safeguard.
- Preserve user changes and history. Keep changes scoped, review diffs, and
  report open verification gaps. Require explicit authorization to push or
  change repository visibility.
