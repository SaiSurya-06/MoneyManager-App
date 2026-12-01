# Partner synchronization remediation

The candidate retains A/B slot mapping, the signed encrypted envelope and its sender binding, private transaction filtering, and the negotiated POST or legacy Apps Script transport. An invite is available after host upload acknowledgment. The host poll now normalizes the response the same way as manual sync and hands a detected guest snapshot directly to the authenticated apply path. It skips an immediate redundant host upload and second GET. Polls do not overlap.

An absent partner snapshot preserves the last successful timestamp and prompts the user to ask their partner to sync. Transport or response errors surface as failures. The legacy upload requires the final assembly receipt or a read-back equal to the uploaded payload. A partial chunk acknowledgment alone is insufficient.

The automated mock covers failed upload gating, private and archived entry filtering, GET and POST transport, redirect handling, authenticated guest data with a spreadsheet prefix, missing partner data and preservation of the last successful timestamp, and rejection of unsigned replacement data. Both-direction create/edit/delete, retry after a real connection interruption, restart persistence, large-history timing, and compatibility with separately deployed partner versions remain blocked pending two Android installations and the intended backend.

## Build 83 follow-up

- V3 sessions bind the room, sender slot, upload ID, dimensions, checksum and creation time. Interrupted or corrupted staging cannot replace the last verified snapshot.
- Successful legacy acknowledgments now require exact read-back. Guest failures keep the room for Retry Sync. Screen text follows real sync progression and the duplicate simulated transfer was removed.
- The bundled backend and Flutter transport exchanged 97,004- and 65,004-byte snapshots in a host integration fixture with the real multi-cell helpers and rejected another room credential. The backend unit tests use a synthetic sheet. The Flutter legacy test injects a truncated “successful” server upload. Production-like Apps Script plus two Android devices are required before closure.
- [Cause and limits](PARTNER_SYNC_ROOT_CAUSE_ANALYSIS.md) · [Deployment instructions](GOOGLE_APPS_SCRIPT_DEPLOYMENT_GUIDE.md)
