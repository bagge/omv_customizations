# Deployment

The project targets OMV 8 but does not use OMV's internal deployment framework.
Review all changes on the development machine, then transfer a tagged checkout
to the NAS.

Run static checks:

    ./tools/validate
    ./tests/shell/check.sh

Preview installation:

    sudo ./tools/install --dry-run

Install code, documentation, examples and inactive systemd units:

    sudo ./tools/install

The installer does not install Borg, create active configuration, initialize a
repository, format storage, or enable a timer. Continue with the Borg module's
provisioning runbook.

To inspect the filesystem payload without touching the host:

    stage=$(mktemp -d)
    ./tools/install --root "$stage"
    find "$stage" -type f -print

