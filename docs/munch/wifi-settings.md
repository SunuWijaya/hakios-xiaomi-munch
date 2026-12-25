# POCO F4 (`munch`) Wi-Fi settings

Notes on the QCA6390 Wi-Fi switches used by the POCO F4 kit (`settings.txt`). All switches can be overridden at boot
without rebuilding the kit.

| Boot-arg | Default in code | What it does |
|---|---|---|
| `wifi_file` | `1` | `1` joins `/redwood/fw/network` automatically at boot; `0` waits for manual selection in Settings > Wi-Fi |
| `wifi_rssi_event` | `1` | `1` reports `APPLE80211_M_RSSI_CHANGED` on link-up and every 5 s so status bar signal bars stay accurate |
| `wifi_rssi_bounds` | `0` | `1` answers `wifid`'s `RSSI_BOUNDS` (106) query so iOS auto-join accepts known networks on reconnect |
| `munch_wifi_autojoin` | `0` (kit: `1`) | `1` lets `hk_wifijoin` re-associate saved networks through `wifid` |
| `wifi_mimo` | `0` | `1` enables 2-stream SMPS (MIMO) capability |
| `wifi_ht_ampdu` | `0` | HT A-MPDU length factor (`1`–`3`: 16, 32, 64 KB; `0` keeps driver default) |
| `wifi_irq` | `0` | `1` uses radio interrupts instead of 100 ms ring polling |
| `munch_wifi_irq` | `0` | `2` enables MHI IRQ vectors 0–2 to wake the QRTR poller |

## Recommended `settings.txt` line for testing

```text
wifi_rssi_bounds=1
munch_wifi_autojoin=1
wifi_mimo=1
wifi_ht_ampdu=3
```

If you assemble the kit with `WIFI_SETUP=settings`, no saved network password is written into the package and Wi-Fi
is configured manually inside Settings > Wi-Fi.
