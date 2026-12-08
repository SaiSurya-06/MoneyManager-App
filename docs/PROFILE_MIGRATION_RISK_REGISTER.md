# Independent profile migration risk register

| ID | Risk / evidence | Severity | Gate and mitigation / release proof |
| --- | --- | --- | --- |
| R1 | Legacy rows have no reliable owner; one-profile or active-profile assignment would invent ownership | Critical | D: explicit consent bound to source digest; mixed graph unresolved → blocked; zero unauthorized assignments |
| R2 | `AppDatabase.instance` and direct SQL callers can read shared or wrong file after an `await` | Critical | B/C: injected immutable context, no fallback, lease barrier and overlapping-ID/stale-result tests |
| R3 | PIN verifier in JSON/SQLite financial exports | High | E: exclude registry/auth from new exports, review legacy copies, test no verifier strings in each format |
| R4 | Device biometrics authenticate an enrolled device user, not a named profile | High | B: destination PIN on switch; bound same-profile re-unlock only, switch-race tests |
| R5 | Cross-file copy/registry activation interrupted | Critical | D: durable journal, stage verification, registry activation last, source retained, fault injection at each state |
| R6 | Transfer/split/recurrence/card graph split across owners | Critical | D: graph mapping and cross-owner conflict block; exact ID/reference/paise reconciliation |
| R7 | Global partner room JSON/secure key and delayed network callbacks expose wrong owner's snapshot | High | E: UUID-scoped state/credentials, generation checks, revocation and A/B room tests |
| R8 | Whole-file restore or Drive filename overwrites another profile | Critical | E: authenticated destination, manifest verification, UUID-specific staging/name and fail-closed restore tests |
| R9 | Reports, notifications or Android widget show previous owner's amounts after switch | High | C/E: clear on lock, UUID paths/keys, stale callback and UI tests |
| R10 | New independent files increase open/switch cost and memory, regressing Build 119 | Medium | B–F: one active DB, bounded caches, profile-mode same-device measurements |
| R11 | Profile deletion/wipe removes original or another UUID; retained backups misunderstood as erased | Critical | E: canonical scoped paths, PIN+confirmation, backup retention choice, no forensic erasure claim |
| R12 | Future intelligence caches/embeddings learn partner or another owner's data | High | C/future gate: UUID-scoped derived store, exclude partner snapshots, switch/restore invalidation |
| R13 | Production-signed upgrade and quantitative Build 119 device comparison unverified | High | F: same-device UAT and signed in-place upgrade proof before any production publication |

Owners: implementation engineer for technical controls, security reviewer for auth/privacy, QA lead for fault/isolation evidence, product owner for historical ownership, retention and UAT decisions. A mitigation is complete only when its stated test or device evidence is recorded.
