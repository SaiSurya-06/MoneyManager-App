# Durable migration and recovery design

SQLite transactions are atomic **within** one file. Registry, legacy DB, destination DB, report files and secure storage cannot be one atomic transaction. A journal in the registry must make every cross-file step inspectable and retry-safe. The original `money_manager.db` stays untouched and is never the destination of a rename.

## Journal record

Store operation UUID, source file/snapshot SHA-256, source schema version, chosen owner UUID, consent version/time, approved mapping digest, staging/target relative paths, expected table counts and paise checks, report manifest hashes, last durable state and error category. Do not store raw PIN, account names or partner payload. Paths are constructed from validated UUIDs; journal path strings are not trusted as arbitrary filesystem paths.

## State machine

```text
legacy_pending -> preflighted -> consented -> snapshot_verified
    -> copying -> destination_verified -> ready_to_activate
    -> active
       \-> failed_recoverable / mixed_blocked / cancelled
```

- `preflighted`: source checked, no destination. `consented`: owner confirmation bound to source digest; if source changes, consent expires.
- `snapshot_verified`: consistent private copy reopened and hashed. `copying`: stage filename unique to operation UUID; never append to an existing target.
- `destination_verified`: immutable stage passed integrity, references, ID and paise checks. `ready_to_activate`: stage and copied reports fsynced; old file retained.
- `active`: destination file exists, registry points to its UUID, context can open. Registry activation is the last logical commit. A second attempt returns the existing verified target instead of copying again.
- `failed_recoverable`, `mixed_blocked`, `cancelled`: no profile finance context is activated from the legacy data. Show reason and recovery options without data exposure.

## Restart and failure rules

On process restart, inspect journal and files before any financial provider starts. If stage is incomplete or corrupt, discard only stage after confirming source snapshot/original integrity and restart from a fresh stage. If a verified target exists but registry is not active, validate target digest and complete activation or remain pending. If registry says active but target is missing/corrupt, fail closed and offer recovery from the retained source; never fall back silently to the shared ledger. Preserve both source and recovery copy until explicit retention action. Low storage, power loss, copy error, report checksum mismatch, foreign-key failure or nonzero paise difference all stop activation.

Secure-storage credential rekey and report-file publication get their own sub-state markers; delete old credential keys only after the new verifier/salt pair is durable and verified. A failed secure-storage write cannot strand a profile without its PIN. No cleanup deletes an unrecognized path or a backup selected for retention.

Required fault-injection tests stop after each state transition, delete/truncate stage, force low storage, fail SQLite open/rename/secure-storage write, interrupt activation, and retry twice. Every recovery must yield exactly one destination ledger or remain safely pending, with the original file intact.
