# Deployment

The project targets OMV 8 but does not use OMV's internal deployment framework.
Review all changes on the development machine, then transfer a tagged checkout
to the NAS.

Run static checks:

    ./tools/validate
    ./tests/shell/check.sh

Preview installation:

    sudo ./tools/install --dry-run

Install code, documentation, examples, inactive systemd units and the managed
operator-command links:

    sudo ./tools/install

The installer does not install Borg, create active configuration, initialize a
repository, format storage, or enable a timer. Continue with the Borg module's
provisioning runbook.

The operator-facing commands `omv-borg-detach`, `omv-borg-detect`,
`omv-borg-restore` and `omv-borg-prune-preview` are linked into
`/usr/local/sbin`. Their implementations remain under
`/usr/local/libexec/omv-customizations`; do not add that internal directory to
`PATH`. The installer is idempotent for links it owns and refuses to replace an
unrelated file or unexpected link in `/usr/local/sbin`.

To inspect the filesystem payload without touching the host:

    stage=$(mktemp -d)
    ./tools/install --root "$stage"
    find "$stage" \( -type f -o -type l \) -print

