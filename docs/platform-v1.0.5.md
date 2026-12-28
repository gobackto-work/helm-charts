# Platform v1.0.5 release packet

## Artifacts and release order

| Component | Chart version | Image or package |
|---|---|---|
| platform | `1.0.5` | `oci://ghcr.io/gobackto-work/charts/platform:1.0.5` |
| town | `1.3.0` | `ghcr.io/gobackto-work/town:1.3.0` |
| pestilence | `1.3.0` | `ghcr.io/gobackto-work/pestilence-control-plane:1.3.0` |
| scarab | `1.1.0` | `ghcr.io/gobackto-work/scarab-agent:1.1.0`, `ghcr.io/gobackto-work/scarab-broker:1.1.0` |

1. Publish the pinned component images before tagging platform `v1.0.5`.
2. Match the tag to `charts/platform/Chart.yaml`. Check the [release workflow](../.github/workflows/release.yml) for registry resolution and package publication.
3. Record image and chart digests before the upgrade. Keep the last deployed values and platform `1.0.4` available.
4. Render the deployment inputs. Check that they preserve the intended sign-in mode and keep account workspaces off.
5. Upgrade Town. Verify sign-in and existing workspace access before an accounts cutover.

The platform chart defaults to legacy mode. It does not apply Town migrations or deploy an accounts overlay.
Pestilence needs PostgreSQL. See the [separate database chart](postgres.md) for prerequisites.

## Prepare the accounts opt-in

The same-cluster cutover requires workspace downtime. Start with Town's sign-in-only accounts preview.
Set `TOWN_AUTH_MODE=accounts` and supply the Town `DATABASE_URL` through a Secret.
Keep `TOWN_WORKSPACE_TENANT_ID` unset. Save this configuration for rollback.
Use the [Town v1.3.0 account store](https://github.com/gobackto-work/town/blob/v1.3.0/docs/account-store.md) for sign-in and provision requirements.

1. Inventory the routes, selectors, replicas, workspace names and storage. Back up the Town and legacy workspace stores. Test restore before migration.
2. Apply the [Town v1.3.0 migrations](https://github.com/gobackto-work/town/blob/v1.3.0/docs/account-store.md#apply-and-verify) to the Town database only. On an empty database, apply `001`, `002` and [`003_workspace_sessions.sql`](https://github.com/gobackto-work/town/blob/v1.3.0/db/migrations/003_workspace_sessions.sql) in order.
3. On an existing sign-in preview, check the session UUID column, its unique constraint and the `active_sessions` view against `003`. Apply `003` only if its changes are absent and `001` and `002` are present. Stop on partial state.
4. Verify the Town runtime role can read `active_memberships`. Check the selected tenant and provisioned GitHub identity.
5. Stage accounts Pestilence at zero replicas with an empty workspace database, separate user and revocation signing keys, and private TLS. Stage maintenance routes and the scoped grants from the [Town v1.3.0 cutover](https://github.com/gobackto-work/town/blob/v1.3.0/docs/workspace-demo.md#stage-the-same-cluster-cutover).

## Switch workspaces during the outage

Do not run both workspace controllers at once.

1. Block legacy workspace routes and mutations. Keep sign-in-only ingress available. Pause automation that restores legacy routes or replicas.
2. Stop legacy Pestilence, brokers, agents and active worker Jobs. Verify compute cannot restart before controller start.
3. Fence the retained workspace names. Check that the guard denies writes for a reserved slug and permits an unused slug.
4. Start accounts Pestilence only. Verify identity mode, private Service selectors, broker reporting routes and TLS certificate validation.
5. Verify effective ForwardAuth targets accounts Town's `/authz`. Keep legacy workspace routes blocked.
6. Set `TOWN_WORKSPACE_TENANT_ID` only now. Match `pestilence-accounts-api` on both services and set `PESTILENCE_URL` to the private HTTPS API.
7. Create, list and open a workspace over HTTPS in a browser. Verify broker reporting and `403` for a saved grant after sign-out.

Do not migrate legacy workspace records or claims into the accounts store.
The release does not deliver durable revocations or close open connections.

## Roll back

For an image-only rollout, restore the previous chart revision and its saved values. Check sign-in and workspace access.
For an accounts cutover, use this order:

1. Block accounts workspace routes and mutations. Stop accounts Pestilence and confirm accounts compute cannot restart.
2. Retain accounts records and volumes. Fence accounts workspace names before legacy Pestilence starts.
3. Restore the saved legacy settings, Service selectors, ForwardAuth target, broker bindings and replica counts. Restore Town's sign-in-only accounts configuration.
4. Verify access with a legacy session before reopening legacy routes. Do not merge, delete or copy data between the stores.

Leave Town migration `003` in place. See the [Town rollback procedure](https://github.com/gobackto-work/town/blob/v1.3.0/docs/workspace-demo.md#roll-back-without-deleting-data).

## Offline checks and operator evidence

Run `bash scripts/verify.sh` with the [verification tools](../scripts/install-tools.sh) and `jq`.
The gate checks dependency metadata and the image references in the Helm render.
It tests the HTTPS rule on a [public fixture](examples/town-accounts-deployment.json), not the chart defaults.

For an opt-in deployment, give the checker a redacted projection of the effective Town Deployment JSON.
Take it from the reconciled Deployment or final deployment input, not the chart defaults.
Keep the `town` container and the three environment entries shown in the fixture.
Resolve references for those entries first. Leave out unrelated environment values and Secret contents.

```sh
jq -esf scripts/check-accounts-transport.jq /path/to/redacted-town-deployment.json
```

This checks for an explicit HTTPS URL. It does not prove certificate trust, routing or a running workload.
Only the operator can approve a phase transition. Stop on failed or missing evidence.
Keep the deployment record in the operator's private repository, not in public CI.
Record each gate's verifier, time, target revision, outcome and evidence reference.
Recheck stale evidence. Do not record credentials, cookies, connection strings, keys or raw Secret manifests.

| Before | Operator evidence |
|---|---|
| Outage | Release job and registry digests, target architecture, backup references, migration checks, grants, staged TLS and restore configuration. |
| Accounts controller start | Legacy route denial, compute shutdown and retained-name guard results. |
| Workspace exposure | Accounts readiness, private Service selector, certificate and hostname validation, and effective ForwardAuth settings. |
| Acceptance | Browser HTTPS access, workspace creation, broker reporting and `403` after sign-out. |
| Legacy reopening | Accounts shutdown, name fences and legacy access with saved settings. |

## Reviewer subagent scopes

Give each reviewer the target revision, the relevant section and only the permitted evidence.
Use read-only tools. Do not delegate cluster calls, writes, rollout, rollback or approval.

| Reviewer | Scope and evidence pointers |
|---|---|
| Build | Check component pins against the Helm render, release job, source commits and digests for the target architecture. |
| Database | Check the pinned Town migrations and the operator's redacted schema, grants, empty store and restore evidence. |
| Routes and isolation | Check the cutover order and redacted TLS, selector, ForwardAuth, retained-name and shutdown evidence. |
| Acceptance | Check operator results for browser access, broker reporting, sign-out denial and rollback readiness. |

Return `gate`, `target revision`, `status`, `evidence reference` and `gap` for each check.
Use `pass`, `fail` or `unverified`. An offline pass does not replace operator evidence.
