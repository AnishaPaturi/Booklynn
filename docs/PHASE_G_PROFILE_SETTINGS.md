# Phase G implementation
- Profile opens a shared Three.js room populated with the account's recent books. Native profile controls retain editing and account operations.
- Notifications opens a correspondence scene populated with the current account's inbox metadata. Selected letters open a readable notification preview and mark the item as read. The native inbox retains links, filters, permissions, and preferences.
- Settings provides a device-level renderer preset. Automatic keeps each scene's existing default. Battery saver uses lower graphics settings and a 30 FPS target. Settings search matches local titles and descriptions and opens the matching control or screen.
- Storage & Sync can copy a short diagnostic summary with the last sync time, pending count, and current sync activity.
- Help search includes rendering and sync troubleshooting.

The branch reuses Phase 5 and the earlier rendering and data layers. No schema change, production deploy, or account migration is included. Custom profile portraits, preference harmonization, and cross-device validation remain pending.
