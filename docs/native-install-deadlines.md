# Native installation recovery (0.7.0 / 0703)

Retains the endpoint and pairing import fixes. The pinned minimuxer builds the
patched native idevice from exact source instead of silently consuming an older
binary. The native Install path bounds command write, status inactivity and total
duration, discards failed service streams and distinguishes an unknown outcome
from explicit rejection. The Swift upload verifies AFC close and staged file
size before submission. Native progress is logged; failed operations release
the service before invalidating its cached tunnel. No install request is replayed.
A missing completion response does not establish whether iOS installed the app.
Check the installed version before attempting another install.

Native synthetic regression: seven tests passed on Linux. FFI and Apple
integration need verification, and on-device acceptance is pending. No claim
that the device-side stall is resolved merely because native waits are bounded.
The combined build also runs the existing Swift regression harnesses.
