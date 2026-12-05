# PROGRESS
Aturan: satu slice aktif. Status: TODO | IN-PROGRESS | DONE | BLOCKED

| Slice | Status | Commit | Catatan singkat |
|---|---|---|---|
| S0 | DONE | 8943bec0 | inventaris dijalankan, data di docs/migration/data |
| A1 | DONE | ef6e85d7 | 55 commit terlabel dari subjek (A=26, B=9, C=20); asal belum terverifikasi |
| A2 | DONE | c1e68a9b | GATES.md: munch 50 titik soc_is, alioth 58 baris board_ (K40 43, Mi 10 15); usulan U1-U6 belum diuji |
| A3 | TODO | | peta file munch -> alioth |
| A4 | TODO | | cek charger K40 |
| A5 | TODO | | cek SMMU kamera K40 |
| A6 | TODO | | cek voting rel kamera K40 |
| A7 | TODO | | cek touch_exit K40 |
| A8 | TODO | | konfirmasi chip K40S dari DTB |
| B1 | TODO | | kerangka devices/redmi-k40s dari Mi 10 |
| B2 | TODO | | board id munch |
| B3 | TODO | | prebuilt dan UEFI |
| B4 | TODO | | xnu-device.patch K40S |
| B5 | TODO | | prepare.py verify |
| C1 | TODO | | display |
| C2 | TODO | | touch |
| C3 | TODO | | audio |
| C4 | TODO | | power |
| C5 | TODO | | kamera dan senter |
| C6 | TODO | | sensor SLPI |
| C7 | TODO | | Wi-Fi, MHI, PCIe, Bluetooth |
| C8 | TODO | | modem |
| D1 | TODO | | charger watchdog K40 (butuh A4 = perlu) |
| D2 | TODO | | SMMU kamera K40 (butuh A5 = perlu) |
| D3 | TODO | | rel kamera K40 (butuh A6 = perlu) |
| D4 | TODO | | touch_exit K40 (butuh A7 = perlu) |
| E1 | TODO | | USB |
| E2 | TODO | | NFC (hanya jika A8: ada) |
| E3 | TODO | | modem, GNSS, IMS |
| E4 | TODO | | fitur generik |
| E5 | TODO | | peta memori 8 GB |
| F1 | TODO | | perakit kit |
| F2 | TODO | | README, kredit, NOTICE |
| F3 | TODO | | regresi K40 |

Urutan: S0 -> A1,A2,A3 -> B1..B5 -> C1..C8 -> E1..E5 -> F1..F3.
A4..A7 -> D1..D4 berdiri sendiri (butuh ponsel K40). A8 sebelum C3 dan E2.

## Slice aktif
- ID: A2 selesai; berikutnya A3
- Sudah dikerjakan: docs/migration/GATES.md (gerbang munch dan alioth, usulan U1-U6, risiko R1-R4)
- Belum: -
- File tersentuh: docs/migration/{GATES,PROGRESS,NEXT}.md
- Pertanyaan terbuka: (1) asal AL/MU/HK hanya dari subjek (A1); (2) munch-vs-alioth-names.txt belum dilihat; (3) 00d121e0, 613e6736, d1f70fc2 mungkin menyentuh partisi vs aturan RAM-only; (4) implementasi hakios_soc_is dan hakios_board_is_alioth/kona_name belum terlihat; (5) gerbang tersirat umi/umi_a650; (6) apakah soc_is("sm8250") juga benar pada build K40 (R1)
- Langkah berikut (satu, konkret): buka chat baru untuk A3 (prompt di NEXT.md)

## Keputusan (jangan dibuka ulang tanpa alasan)
- Paket baru: devices/redmi-k40s, board id: munch
- Branch kerja: redmi-k40s; main hanya dibaca
- Dasar delta munch: 63fc2b4..main

## Fakta terverifikasi (sumber: file:baris atau log)
- Repo alioth memakai overlay per perangkat dan menjaga file upstream lewat prepare.py verify (sumber: devices/xiaomi-mi-10/README.md di hakios-alioth)
- Pemilihan board saat runtime lewat /chosen hakios-board (sumber: devices/redmi-k40/overlays/xnu/files/bsd/dev/hakios.board.c)
- Patch munch di atas dasar HakiOS dimulai dari f536ecc, induknya 63fc2b4 (sumber: riwayat commit Akhdaa/hakios-xiaomi-munch)
- hakios_soc_is tidak muncul di pohon redmi-k40s di luar docs/ dan tools/migration/ (sumber: git grep, A2)
- hakios.board.c milik Mi 10 tidak punya is_alioth/kona_name/panel_height; paket saudara boleh punya board.c sendiri (sumber: git grep, A2)
- hakios_board_panel_height() mengembalikan 2340 untuk non-alioth (sumber: hakios.board.c:101 di overlay K40)
