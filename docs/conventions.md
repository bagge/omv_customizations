# Repository conventions

## Modules

A module is self-contained below `modules/NAME`. It should provide a README,
configuration examples, tests and operational documentation. Installation must
not activate a module or invent host-specific configuration.

## Configuration

Runtime configuration uses literal `UPPER_CASE=value` lines. Values are not
evaluated as shell, quotes have no special meaning, duplicate keys are rejected,
and inline comments are not supported. Lists use one literal value per line,
with blank lines and lines beginning with `#` ignored.

Host profiles may contain paths, UUIDs and policy choices. Secrets never belong
in profiles or Git.

## Shell

Scripts use Bash strict mode, arrays for command arguments, explicit absolute
paths in configuration, and an exclusive lock around operations. A failed
safety check stops the operation; it must not silently select a fallback disk or
source.

## State

Small state files are replaced atomically. They are operational metadata, not a
source of truth for disk identity. Disk identity always comes from the actual
filesystem and Borg repository.

