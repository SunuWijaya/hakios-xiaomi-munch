# GATES — gerbang pemilihan perangkat (slice A2)
Sumber: `git grep -n 'hakios_soc_is\|hakios_board_'` pada origin/main (munch, 53 baris) dan redmi-k40s (alioth, 140 baris), ditempel pengguna 2026-12-06.
Kolom file:baris dan kondisi = [terverifikasi] (dari hasil grep). Kolom/bagian "Usulan" dan "Risiko" = [perlu dicek].
Catatan sumber: dari origin/main hanya 40 dari 53 baris yang ditempel langsung. 13 sisanya (hakios.lx.c 2, hakios.wifi.c 5, hakios.version.h 1, MiniIOMobileFramebuffer.cpp 5)
diambil dari docs/migration/data/munch-gates.txt (inventaris S0). Jumlah per file cocok dengan `git grep -c`; 40 baris pertama identik dengan grep langsung.

## 1. Dua mekanisme
- Munch: `hakios_soc_is("sm8250"|"sc7280")`. Didefinisikan di drivers/core/hakios.version.c:48, dideklarasikan di xnu/files/bsd/sys/hakios.version.h:15.
  53 baris = 50 titik pakai + 1 definisi + 2 deklarasi (version.h:15, MiniIOMobileFramebuffer.cpp:57).
- Alioth: `hakios_board_*` di overlay (addr/number = lookup data; kona_name; is_alioth; panel_height).
  140 baris = 58 baris kode (K40 43, Mi 10 15) + 82 baris dokumen/alat migrasi yang diabaikan (CONTEXT.md 3, NEXT.md 2, data/alioth-gates.txt 22, data/munch-gates.txt 53, inventory.sh 2).
- `hakios_soc_is` tidak ada di pohon redmi-k40s di luar docs/ dan tools/migration/ (0 hasil). Di sana tidak ada definisinya.

## 2. Gerbang munch (origin/main) — 50 titik pakai
Pola umum di file bersama: `if (soc_is("sm8250")) {jalur munch} else if (!soc_is("sc7280")) {jalur lain}`. Tiga cabang: sm8250, sc7280, sisanya.
Cabang "sisanya" kemungkinan jalur Kona/alioth. [perlu dicek]

### 2a. devices/munch/ (khusus munch, 10 titik; semua `soc_is("sm8250")` sebagai penjaga, sering digabung boot-arg)
| File | Baris: kondisi |
|---|---|
| drivers/audio/hakios.munch_amp.c | 601: boot-arg `sound`>=4 && sm8250 |
| drivers/camera/hakios.munch_camera.c | 2504: !sm8250 \|\| !`munch_cam` \|\| level==0 |
| drivers/camera/hakios.munch_torch.c | 687: !sm8250 \|\| !`munch_torch` \|\| level==0 |
| drivers/display/hakios.munch_flip.c | 254: !sm8250 \|\| !maps() ...; 311: !sm8250 \|\| !maps(); 570: !`munch_flip` \|\| on==0 \|\| !sm8250 |
| drivers/display/munch_dsi.c | 825: panel_hz==0 \|\| panel_dcs==0 \|\| level==1 \|\| !sm8250; 1279: !sm8250 |
| drivers/modem/hakios.munch_modem.c | 1898: !sm8250 \|\| !`munch_modem` \|\| look_level==0 |
| drivers/sensors/hakios.munch_slpi.c | 5268: !sm8250 |

### 2b. drivers/ (file bersama, 36 titik)
| File | Baris: kondisi |
|---|---|
| drivers/audio/hakios.adsp.c | 3767: sc7280; 3789: sm8250; 3807: else if !sc7280 |
| drivers/audio/hakios.mic.c | 1247: bolero_version==0 && sm8250; 2132: sm8250 |
| drivers/audio/hakios.sound.c | 2056: sm8250; 2065: else if !sc7280; 2073: !`sound_below` && sm8250 |
| drivers/audio/hakios.speaker.c | 1238: !sc7280 |
| drivers/camera/hakios.camera.c | 4436: `munch = soc_is(sm8250)`; 4476: quiesce!=NULL && sm8250 |
| drivers/gpu/hakios.adreno.c | 4389: sm8250; 5525: sm8250; 5533: else if !sc7280 |
| drivers/haptic/hakios.haptic.c | 1095: sm8250; 1100: else if !sc7280 |
| drivers/input/hakios.buttons.c | 545: !sm8250; 898: sm8250; 904: else if !sc7280 |
| drivers/power/hakios.battery.c | 217: sm8250 -> return (fuel gauge munch di hakios_munch_battery.c) |
| drivers/power/hakios.cpufreq.c | 194: !sm8250; 278: sm8250 && ...; 299: sm8250 && ...; 1138: sm8250; 1148: else if !sc7280; 1181: `gov = sm8250 ? 1 : 0`; 1186: ... && sm8250 |
| drivers/power/hakios.thermal.c | 477: `munch_thermal = soc_is(sm8250)`; 492: else if !sc7280 |
| drivers/wifi/hakios.lx.c | 232: sm8250; 241: `return soc_is(sm8250)` (fungsi predikat) |
| drivers/wifi/hakios.wifi.c | 4218, 4404, 4455, 4679: sm8250; 4683: !sc7280 |

### 2c. xnu/ (4 titik pakai + 2 baris non-pakai)
| File | Baris: kondisi |
|---|---|
| xnu/files/bsd/sys/hakios.version.h | 15: deklarasi |
| xnu/files/iokit/Kernel/MiniIOMobileFramebuffer.cpp | 57: extern; 1019: gScan!=0 && sm8250 && kernel_thread_start(scanProbe); 1108: gFBBack==1 && sm8250; 1346: !sm8250 \|\| flip_probe==NULL \|\| scan_source==NULL ...; 4144: `coordinated = gScreenPower==1 && sm8250 && ...` |
| drivers/core/hakios.version.c | 48: definisi `hakios_soc_is(const char *soc)` |

## 3. Gerbang alioth (redmi-k40s) — 58 baris kode
Semua jalur di overlay `devices/redmi-k40/overlays/xnu/files/...` kecuali dicatat lain.

### 3a. Cabang `hakios_board_is_alioth()` (jalur hanya untuk alioth)
| File:baris | Kondisi |
|---|---|
| bsd/dev/alioth_dsi.c:849 | `!is_alioth` -> return |
| bsd/dev/alioth_dsi.c:970 | `!is_alioth \|\| !dsi_init()` -> return 0 |
| bsd/dev/hakios.adreno.c:2536 | `alioth = umi_a650 && is_alioth` |
| bsd/dev/hakios.mic.c:1843 | `!is_alioth` |
| bsd/dev/hakios.usb.c:1189 | `!is_alioth` |
| iokit/Kernel/MiniIOMobileFramebuffer.cpp:3822 | `!is_alioth \|\| !on \|\| gBacklight != NULL` (3336: extern) |
| devices/redmi-k40/tools/patch-mic-alioth.py:163 | teks `if (!hakios_board_is_alioth()) {` di skrip penambal mic |
| bsd/dev/hakios.display.c:384 | `umi ? (is_alioth ? "alioth/Kona" : "UMI/Kona") : "Yupik"` (hanya string log) |
| bsd/dev/hakios.board.c:101 | `return is_alioth ? 2400 : 2340;` (di dalam `panel_height`, baris 99) |

### 3b. `hakios_board_panel_height()` — dipakai di bsd/dev/hakios.display.c:231, 233.

### 3c. `hakios_board_kona_name()` — definisi hakios.board.c:79; pemakai: hakios.display.c:364, hakios.thermal.c:151, umi_keys.c:193 (`!kona_name(...)` sebagai syarat), umi_wifi.c:533 (hasil dibuang).
Arti nilai kembalinya belum terlihat. [perlu dicek]

### 3d. Lookup data `hakios_board_addr/number(nama, default)` — bukan cabang perangkat, nilai dari DT dengan default (14 titik)
| File:baris | Nama |
|---|---|
| hakios.adreno.c:2923, 2929 | pil_gpu, pil_gpu_size (dalam `umi_a650 ? ... : ZAP_MEMORY_REDWOOD/SIZE`) |
| hakios.adsp.c:3516, 3517 | pil_adsp, pil_adsp_size |
| hakios.cpufreq.c:137, 737, 811 | epss, cmd_db, rsc |
| hakios.display.c:40, 42, 45 | gcc, dispcc, intf (45: `umi ? 0x0ae6b800 : 0x0ae36000`) |
| hakios.slpi.c:5407, 5408 | pil_slpi, pil_slpi_size |
| hakios.thermal.c:56, 57 | tsens0, tsens1 |

### 3e. Definisi dan deklarasi
- bsd/dev/hakios.board.c: 32 addr, 45 number, 58 report (65: memakai addr), 79 kona_name, 86 is_alioth, 99 panel_height.
- bsd/sys/hakios.board.h: 19 addr, 21 number, 23 report, 25 kona_name, 26 is_alioth, 27 panel_height.

### 3f. devices/xiaomi-mi-10 (pola paket saudara, 15 baris)
hakios.board.c: 23 addr, 36 number, 49 report, 56 memakai addr. hakios.board.h: 18, 20, 22 (addr, number, report). hakios.cpufreq.c: 58, 354, 426. hakios.display.c: 39, 41, 44 (`umi ? ... : ...`). hakios.thermal.c: 55, 56.
Paket Mi 10 punya hakios.board.c/h sendiri dan tanpa is_alioth, kona_name, panel_height (tidak ada di hasil grep).

### 3g. Gerbang tersirat (tidak terjaring grep ini)
Variabel `umi` (display.c:45, 384) dan `umi_a650` (adreno.c:2536, 2923, 2929) memilih jalur UMI vs Yupik/Redwood tanpa memanggil `hakios_board_*`. Definisinya belum terlihat. [perlu dicek]

## 4. Usulan penyatuan [perlu dicek]
- U1. Sumber kebenaran tunggal: DT `/chosen hakios-board`. Tambah nilai `"munch"` (board id sudah diputuskan: munch).
- U2. Paket `devices/redmi-k40s/` membawa `hakios.board.c/h` sendiri (seperti Mi 10) dengan API alioth tak berubah, ditambah `hakios_board_is_munch()`. K40 tidak mengompilasi overlay ini, jadi perilaku K40 tidak berubah.
- U3. `hakios_soc_is()` di overlay K40S dibuat shim tipis: `"sm8250"` benar bila board==munch, `"sc7280"` selalu salah. 50 titik pakai munch tidak perlu diedit, sehingga diff migrasi tetap kecil.
  Syarat: definisi di hakios.version.c:48 tidak boleh diubah (file bersama), jadi shim harus menggantikannya lewat overlay.
- U4. 7 titik `is_alioth` (3a, tanpa baris string log dan skrip) pada K40S memakai jalur non-alioth (false) sampai slice pemiliknya memutuskan: dsi -> C1, mic -> C3, usb -> E1, framebuffer -> C1, adreno -> E4.
  Pengecualian: `panel_height` butuh cabang munch.
- U5. Lookup data (3d): tidak perlu cabang kode. K40S cukup menyediakan nilai DT atau default sendiri.
- U6. Gerbang tersirat (3g): butuh grep tambahan sebelum K40S menyalin file terkait.

## 5. Risiko [perlu dicek]
- R1. CONTEXT.md menyebut satu SoC (SM8250-AC) untuk K40 dan K40S. Jadi `soc_is("sm8250")` tidak boleh dibiarkan berarti "silikon". Harus berarti board munch. Kalau tidak, jalur munch bisa aktif di K40.
  Cek string versi kernel build alioth di A8/A3.
- R2. `panel_height` mengembalikan 2340 untuk semua yang bukan alioth (hakios.board.c:101). Pada munch itu salah bila panelnya 2400 baris; nilai munch dicek di C1.
- R3. MiniIOMobileFramebuffer.cpp ada di dua sisi dengan gerbang berbeda (K40: backlight is_alioth; munch: scan/flip sm8250). Satu overlay K40S tidak bisa menyalin salah satunya begitu saja. Masuk A3/C1.
- R4. Nama file sama di `drivers/` (munch) dan `bsd/dev/` (overlay K40), mis. hakios.adsp.c, hakios.mic.c, hakios.thermal.c, hakios.cpufreq.c, hakios.display.c, hakios.adreno.c, hakios.usb.c. Isinya terpisah, dan pemetaannya masuk A3.

## 6. Belum terlihat
- Implementasi `hakios_soc_is` (hakios.version.c:48) dan `hakios_board_is_alioth/kona_name` (hakios.board.c:79-101).
- Baris alioth-gates.txt 1, 6, 7, 9 dan munch-gates.txt 2, 3, 5, 14, 52, 55: cocok pola `"alioth"` atau `-sm8250-` pada inventaris, tapi bukan hasil grep A2.
- Definisi `umi`, `umi_a650`.
