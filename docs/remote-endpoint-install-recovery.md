# Remote endpoint reliability: investigation and acceptance criteria

This development branch is for a client-side reliability fix. It does not change pairing authentication, entitlement checks, server policy, or iOS installation authorization.

## Reproduced behavior (sanitized)
An installation via an explicitly configured remote endpoint successfully authenticated, signed the app, and transferred the IPA through AFC. During transfer, a background reachability probe failed and service discovery could not recover the port. The observer cleared the gateway endpoint and invalidated its cached remote-pairing adapter and handshake. AFC still finished, but the next installation-proxy operation failed because the gateway endpoint was nil. A subsequent probe recovered connectivity. A later attempt showed a similar transient invalidation during installation. The initial probe failure is not established by this evidence.

No real device identifiers, private addresses, credentials or raw logs are included here.

## Verified source locations
- Reproduced SideStore source baseline: 044bd72ad4eb270c3900bd04dc6f508d0ac474db; minimuxer dependency 12be70dc2627307a16bfd2dc7a009080d5bec909.
- Development baseline: SideStore develop 613382511840fe3a8bcbb604eeb16edee492ce8e; minimuxer f7799c48a95a09ec4c94a8df58b0a55e0d8bb2bb.
- Both dependency revisions contain the remote-server branch of Sources/Services/NetworkObserverService.swift that clears the endpoint and notifies detachment on an unsuccessful reachability check.
- Sources/Services/DeviceConnectionManager.swift performs the probe and caches reachability; Sources/Services/DeviceEndpoint.swift forwards clear/update to the gateway.
- DeviceGateway/BaseDeviceGateway.swift invalidates the connection when its endpoint changes.
- Common/MinimuxerConstants.swift sets a 250 ms default TCP probe timeout in both inspected baselines. SideStore's Developer Options exposes an override. The actual configured timeout on the affected device is not established.
- The fix belongs primarily in minimuxer: https://github.com/mimiosuo/minimuxer/tree/fix/remote-endpoint-install-recovery

## Proposed implementation
1. Keep explicit configuration separate from observed reachability. Continue reporting unreachable status accurately.
2. Debounce temporary probe failures and reject stale async probe results after configuration changes.
3. Coordinate connection lifetime with active operations; distinguish explicit configuration changes and actual transport failure from a failed advisory probe.
4. Use bounded reconnection for safe operations and finite timeouts; do not blindly retry installation after an ambiguous result. Reconcile actual installation state first.
5. Preserve normal authentication, pairing, VPN selection and installation checks. Do not retain an old endpoint after an explicit configuration change or sign-out.

## Acceptance tests
Use deterministic mocked probe and operation outcomes before device testing.
- Transient unreachable result during AFC upload followed by recovery.
- Transient unreachable result between successful upload and installation request.
- Unreachable result during an installation callback.
- Persistent loss returns a bounded actionable error; no indefinite progress or duplicated installation.
- Explicit endpoint/protocol changes and logout retire the previous session.
- Concurrent or late probe results cannot overwrite newer configuration.
- Local VPN behavior, startup without configuration, and normal refresh/install remain correct.
- Build the fork with the intended pinned dependency; validate standalone SideStore and the integrated LiveContainer distribution on a real device.

Status: repositories and development branches prepared. Implementation, native compilation, regression execution, and iPhone acceptance remain outstanding.
