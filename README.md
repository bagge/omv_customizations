# OMV customizations

Version-controlled, reviewable customizations for an OpenMediaVault NAS. Each
customization is an independent module; the first module implements encrypted,
rotating BorgBackup repositories on two offline/online USB disks.

Nothing in this repository assumes the development machine is the NAS. The
installer only copies files, supports a staging root and dry-run mode, and does
not format disks, initialize repositories, install packages, or enable timers.

## Layout

- `modules/` contains self-contained customizations.
- `lib/` contains small shared shell libraries.
- `profiles/` holds non-secret host-specific overlays.
- `tools/` contains validation and installation helpers.
- `docs/` records repository-wide architecture and operating conventions.

Start with [the Borg module](modules/borg-backup/README.md), then review
[deployment](docs/deployment.md) and the module's
[provisioning runbook](modules/borg-backup/docs/provisioning.md).

## Safety principles

- Unknown or ambiguous storage fails closed.
- Destructive storage operations are never automated.
- Secrets are never stored in Git.
- Restore operations default to a new staging directory.
- OMV-generated configuration is captured for reference, not blindly restored.

