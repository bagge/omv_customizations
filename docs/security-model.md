# Security model

The design protects primarily against accidental deletion, primary-array
failure, corruption detected by Borg, and ransomware that cannot reach the
offline disk.

It does not claim to protect the connected disk from an attacker with NAS root
access. Such an attacker can read automation credentials and access block
devices. Private, short-lived mounts reduce ordinary exposure but are not a
root-level security boundary. A separate append-only backup server would be a
different architecture.

Repository confidentiality and authentication use Borg 1.4
`repokey-blake2`. Each disk has an independent key and passphrase. Passphrases
are root-only local files; exported keys and recovery copies of passphrases must
also exist away from the NAS and both backup disks.

The timer never formats, partitions, initializes, repairs, breaks locks, deletes
repositories or chooses an unknown disk. Borg `check --repair` is deliberately
absent from all automation.

The manual hot-plug helpers use the same operation lock and repository identity
checks. Logical detachment requires the operator to confirm the configured disk
ID. Detection scans only one unambiguously resolved PCI/ATA port; it does not
scan every storage controller or depend on transient SCSI host numbers.

