# SayKey Passport companion handoff

This branch adds AI Passport support to SayKey. The Mac app still accepts on-screen touch. When a Passport is connected over USB or BLE, the three buttons map to delete, Enter, and hold-to-talk. Passport microphone audio is recognized on the Mac and inserted into the focused field or draft.

See the workspace handoff at `/Users/peterpan/体感游戏/HANDOFF.md` for device state, protocol, and unverified checks.

## Build

```bash
bash build.sh
open target/SayKey.app
```

Grant Accessibility, Speech Recognition, and Bluetooth when asked.

## Switch Macs

- Plug the Passport into another Mac that is running this app. USB wins while that Mac is sending `SK PING`.
- Or long-press Passport DOWN to drop BLE, then use the SayKey menu item `Passport 改用蓝牙` on the other Mac.
- `Passport 让出当前 Mac` releases the current host.

Do not open a pull request unless asked.
