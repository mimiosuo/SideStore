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

## Implementation and build handoff

The implementation pins the forked minimuxer dependency at
`6daf35f9f9052937c84cce4fef98402e9a3a59fc`. Explicit endpoint configuration
survives negative advisory probes. The remote probe policy uses a 1500 ms
default, a bounded 250–5000 ms range, and one confirmation attempt. Discovery
is candidate-only; a validated candidate cannot replace the port while a
native operation is active. Native operations are serialized with a
configuration snapshot; gateway handle invalidation happens on the native
queue, rather than in a monitor callback. Staging and installation compare
the endpoint/pairing session identity. Installation and upload calls are
not replayed on ambiguous failures.

Caller deadlines for AFC staging and installation are 600 s and 300 s
respectively. These deadlines do not cancel opaque native calls: a running
call that exceeds its deadline quarantines the gateway until it returns, then
releases native resources on the owning queue. An unknown install outcome
must be checked on the device before another attempt. The earlier confirmed
upstream 250 ms default is replaced, but a user's explicit override remains.

Standalone regression source tests cover probe failure/recovery, explicit
endpoint removal, snapshots during a simulated native call, rejection of
port changes during active operations, deadline reporting, quarantine and
recovery. A dispatch-only GitHub Actions workflow runs the Swift harness
before building and verifying the standalone IPA. The build remains
SideStore 0.7.0, build 0701, without changing its app identity. Source checks
are not a substitute for the native build or real iPhone installation tests.
Integrated LiveContainer packaging and on-device acceptance remain separate
validation steps. The build workflow is for admission through KS5 Dev Broker,
not direct dispatch.
