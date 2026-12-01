# Partner sync root cause analysis

The owner reproduced the Build 83 errors during Android profile UAT. The host reported its upload ready, the guest showed “Connected but failed to sync initial data,” and the host subsequently reported corrupt or incomplete peer data.

A controlled client test reproduces a concrete false-success path. A legacy server can reply `assembled` while storing only part of the upload. Build 83 accepted that final acknowledgment without reading back the successful upload. Build 28 likewise used the shared legacy chunk keys and trusted successful response strings. Build 83 additionally negotiated a single POST for compatible deployments, which also accepted the acknowledgment alone. Build 83 hid the actionable guest failure behind a generic message and the UI started another sync from a simulated progress dialog.

The legacy server stores chunks under repeated sender/index keys without an upload ID or checksum. Interrupted requests from different runs can therefore contribute to one assembly. The two older templates are not evidence of which source the live Web App deploys. The endpoint and deployment version were unavailable, so the precise UAT incident cause remains unconfirmed.

An independent code review found that legacy disconnect cleanup inferred imported records from matching names and transaction fields and deleted those rows from the personal database. That cleanup and the partner-to-local account overwrite path were removed. Partner views use isolated state. [Protocol](PARTNER_SYNC_PROTOCOL_SPECIFICATION.md)
