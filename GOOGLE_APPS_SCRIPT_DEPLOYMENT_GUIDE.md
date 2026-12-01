# Deploy Partner Sharing protocol v3

Use `assets/gas_sync_template.js` or **Copy Apps Script** in Partner Sharing. The older Node and Apps Script examples under `sync-server` implement legacy transports.

1. With the spreadsheet owner's approval, preserve the current script version and a private copy of its sheet. Keep the spreadsheet restricted to authorized owners.
2. In Apps Script, copy the bundled source into the project, save, and use **Deploy → Manage deployments → Edit → New version**. Execute as the owner and use the required Web App access setting. Confirm the endpoint still points to the intended spreadsheet. A separate explicit deployment is required when testing.
3. From a trusted terminal or browser, verify the public capability response using the deployment's `/exec?action=test&client=3` endpoint. It should return `ok:snapshot-v3`. Use synthetic data for two-device verification. Do not share invitations publicly.
4. Old encrypted rooms can remain on the legacy sheet for compatibility. To migrate to authenticated staging, have the host create a new room after upgrading, and share a new invitation privately. Confirm both directions before retiring the old invitation. The new room uses `SyncSnapshotsV3`, separate from `SyncData`.
5. To roll back the script, select the previous deployment version. V3 rooms deliberately stop syncing on old versions. Both devices retain cached partner data. Restore the v3 deployment to resume, or explicitly create a compatible legacy room with separate credentials. Preserve both sheets and old versions during rollback.

No live deployment was supplied, modified or tested during this change.
