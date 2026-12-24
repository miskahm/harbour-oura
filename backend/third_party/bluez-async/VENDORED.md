# Vendored: bluez-async 0.8.2 (patched)

Provenance: vendored from the `bluez-async` 0.8.2 crates.io package
(<https://crates.io/crates/bluez-async>), authored by Andrew Walbran and
David Laban. Upstream license: `MIT OR Apache-2.0` (the crates.io package
does not ship the license texts; see the upstream repository
<https://github.com/aluren/bluez-async> / <https://gitlab.freedesktop.org/dban/bluez-async>).

Local modification (single patch in `src/lib.rs`, `Discovery::start` path):
upstream unconditionally calls `adapter.set_powered(true)` before starting
BLE discovery. On Sailfish OS this fails or is unwanted when the adapter is
already powered / managed by connman, so the patched version skips the call
when `Adapter.Powered` is already true. Errors from BlueZ that carry an empty
message are mapped by the helper (`backend/helper/src/error.rs`) into an
actionable "Bluetooth is off or unavailable" message.

Applied via `[patch.crates-io]` in `backend/Cargo.toml`.
