# Host profiles

A host profile is a non-secret overlay using the target filesystem layout, for
example:

    profiles/nas/etc/omv-customizations/borg-backup/backup.conf

Profiles may record filesystem UUIDs, source paths and enabled modules. Never
store Borg passphrases, exported keys, SSH private keys or application secrets
here. The initial implementation deliberately does not install profiles
automatically; configuration is reviewed and copied during provisioning.

