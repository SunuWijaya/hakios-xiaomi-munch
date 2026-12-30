# iOS 16 на POCO F4 / Redmi K40S (`munch`)

[English](README.md) · [中文](README.zh.md) · Українська

> **Звіти про помилки та виправлення вітаються.** Знайшли баг, маєте запитання або знаєте, як щось виправити? Відкрийте
> [issue](https://github.com/Akhdaa/hakios-munch/issues). Повідомляючи про проблеми із запуском або залізом, додавайте
> модель телефона, обсяг ОЗП, регіон, версію Android/прошивки та список `reserved-memory` — але прибирайте серійні номери,
> IMEI, назви/паролі Wi-Fi, `identity.json` та адреси Bluetooth/MAC.

Штатний користувацький простір iOS 16.5 (`20F66`) на **Xiaomi POCO F4 / Redmi K40S** (`munch`, Qualcomm Snapdragon 870 /
**SM8250-AC**, Adreno 650, UFS), що працює на відкритому ядрі Darwin від Apple (XNU `xnu-8796.121.2`) із власним
завантажувачем і драйверами.

**За замовчуванням нічого не прошивається (завантаження з ОЗП).** Завантажувач передається в ОЗП через `fastboot boot`
із комп'ютера, iOS працює з ОЗП упродовж одного сеансу, а перезавантаження повертає телефон в Android із недоторканими
даними; саме так `start.bat` із комплекту запускає iOS. Системний образ і необов'язкові постійні дані iOS (`HFS+`) також
можна зберігати як образи Android DSU (файли, які Android тримає у власному сховищі `/data/gsi/dsu`, без перерозмітки
розділів).

**Необов'язково, без комп'ютера (експериментально, не перевірено на POCO F4):** перенесений із `hakios-alioth` автономний
подвійний запуск через `boot_a` доступний за прапорцем `LOADER_BOOTPART=1` ([docs/munch/dualboot.md](docs/munch/dualboot.md)).
На реальному залізі POCO F4 його ще **не тестували**; типовим залишається суворо RAM-завантаження.

iOS бачить телефон як iPhone X (`iPhone10,3`). **Останній реліз:
[munch kit 1.6](https://github.com/Akhdaa/hakios-munch/releases/tag/kit-v1.6)**.

## Що працює

«Працює» означає, що функцію перевірено безпосередньо на телефоні під час запуску з ОЗП або DSU, а не лише скомпільовано.
Подробиці та вимірювання по підсистемах: [docs/munch/status.md](docs/munch/status.md) та
[devices/munch/README.md](devices/munch/README.md). Документація пристрою: [docs/munch/](docs/munch/README.md). Усі
параметри завантаження: [docs/boot-args.md](docs/boot-args.md).

| Підсистема | Стан | Деталі |
|---|---|---|
| Завантаження | працює | `fastboot boot`, далі завантаження системного образу в ОЗП (~100 с) або швидкий запуск із Android DSU (`start.bat`, пункт меню 2) |
| Дисплей | працює | 120 Гц за замовчуванням у комплекті (`PANEL_HZ=60` для 60 Гц); яскравість, автояскравість і Night Shift. Повзунок не рухається за автояскравістю, як і в `hakios-alioth` |
| Доступність | працює | AssistiveTouch, Центр керування, жирний шрифт, Night Shift, автояскравість і пробудження дотиком (увімкнено за замовчуванням; Settings > Accessibility > Touch) |
| Введення | працює | 10-пальцевий сенсорний екран (`touch_skip_zero=1` увімкнено за замовчуванням для фільтрації нульових звітів на замінних екранах FocalTech; `touch_skip_zero=0` вимикає), кнопки живлення та гучності |
| CPU | працює | `cpus=7` за замовчуванням (у `settings.txt` є необов'язковий пресет `#cpus=8`); частоти змінюються за навантаженням (опційно `cpufreq_hwtop=1`) |
| GPU | працює | Adreno 650 через Mesa (freedreno): OpenGL ES 1/2/3, GLKit, SceneKit, SpriteKit, Core Image. Вкладка GPU у System Check: 83 з 83 пройдено. `gpu_umem=1` (за замовчуванням) розміщує великі клієнтські буфери в пам'яті задачі з 3,5 ГБ віртуального простору GPU (`SPACE_TABLES=1800`), також є змішування шарів GPU `fb_applayer=0` і опційний `gpu_ledger` / вивільнення пам'яті |
| Metal | працює | у встановлених застосунках (`metal=1`), із `metal_fd_sync_prog=1`, `metal_split_zs=1` (окремі вкладення глибини/трафарету), підтримкою AIR 1.8 bitcode, синхронізацією IOSurface у `HakiosMetalCA`, захистом COW у `vm_map` та `vtfix`. Вкладка Metal у System Check проходить із `metal_plugin=1` у `settings.txt`. Робочий стіл залишається на OpenGL ES (опційно `fb_compose=1`) |
| Wi-Fi | працює | QCA6390; підключається до заданої мережі під час запуску (`wifi_file=1`) або через Settings > Wi-Fi; у `settings.txt` налаштовуються `wifi_rssi_bounds=1`, `munch_wifi_autojoin=1`, `wifi_mimo=1` та `wifi_ht_ampdu=3` |
| Bluetooth | працює | навушники й колонки підключаються та відтворюють звук (комплект бере аудіоплагін iOS із вашого IPSW). `bt_hid=1` підтримує Bluetooth-клавіатури й миші через `libhakios.bthid.dylib` (увімкніть AssistiveTouch для курсора). Якщо перевірка BD_ADDR не проходить, використовується хеш серійного номера без читання `/mnt/vendor/persist`. Інші пристрої бачать телефон як «iPhone» |
| Звук і мікрофон | працює | обидва динаміки (у `settings.txt` доступний `amp_lead_ms=40` для пробудження TFA9874); Voice Memos записує звук |
| Камера | працює | основна ширококутна та фронтальна в Camera.app; надширококутна не запускається. Magnifier відкривається (`cam_noprimary=1`, `cam_bigout=1` за замовчуванням; живий попередній перегляд ще в роботі) |
| Ліхтарик | працює | із Центру керування, включно з рівнями яскравості |
| ІЧ-передавач | працює | `/dev/hakios-ir` (`ir=2` за замовчуванням; `ir=0` вимикає), `irtool` і вкладка IR у System Check 1.11 |
| Вібровідгук | працює | Awinic AW86927 (програмне обмеження підсилення `haptic_cap`; параметр `haptic_bst_vo` від AW8697 в `alioth` на POCO F4 не використовується) |
| Сенсори | працює | SLPI датчик освітлення, акселерометр/гіроскоп (200 Гц), компас і вектор обертання (50 Гц); датчик наближення (`prox=1`) запускає службу, але поки не знаходить сенсор у SEE |
| Батарея | працює | рівень заряду та заряджання (`munch_charge=1`); необов'язковий захист вимкнення при низькому заряді (`lowbatt=1`); від порту ПК заряджається повільно |
| Стільниковий зв'язок | частково | X55, одна SIM зі штатним CommCenter як у RAM-режимі, так і в DSU keep-data (`dsu_data=1`): значок LTE, рівень сигналу, Settings > Cellular та мобільні дані (`munch_cc_kernel_data=1`). Дзвінки й SMS ще не працюють. Dual SIM (`munch_dsds=1`) вимкнено за замовчуванням і не перевірено з цим каналом даних. Рекомендовано холодний старт |
| Геолокація та Погода | працює | X55 GPS передає координати в Location Services (Maps, компас) у RAM-режимі та в DSU keep-data (90 с очікування первинної ініціалізації HFS+); Weather працює через Open-Meteo |
| NFC | частково | NXP SN100 відповідає та запускає зчитувач (`nfc=2`); сесії Core NFC (`corenfc`); зчитування реальних карток ще не перевірено на цьому телефоні |
| Код-пароль | працює | встановлення, зміна та розблокування код-паролем (образ `MUNCH_PASSCODE=1`), із постійним `keybag_load`, узгодженням `no-effaceable-storage` і захистом екрана блокування в режимі keep-data |
| Автоблокування | працює | дотримується таймауту з Settings; без попереднього затемнення |
| Термоконтроль | частково | під нагрівом головне ядро й GPU знижують частоту; аварійна зупинка на 105 °C ще не спостерігалася |
| Застосунки, Sileo, Files | працює | Вбудовані офлайн-IPA (`System Check 1.11`, `Map 2.0`, `LocalSend 1.19.0`), надсилання по Wi-Fi (`apps-push.ps1`), `sysapps_rescan=1` за замовчуванням (`sysapps_rescan=0` вимикає), Sileo (`JB=1`) із підготовкою `/var/jb/prep.sh` при старті (`rc.jb`), `Files -> On My iPhone` на `ramfs` та будильники Clock (`mobiletimerd`) |
| DSU | працює | необов'язковий системний образ Android DSU (`start.bat`, пункт меню 2 автоматично вмикає keep-data на HFS+ у `userdata_gsi`, якщо встановлено область даних; `CONFIG_HAKIOS_UFS=y` за замовчуванням); підтримує вкладену `/data/gsi/dsu/dsu` і пласку `/data/gsi/dsu` структуру, розділені образи `libfiemap`, кешований холодний запуск із fastboot (`dsu-binding.json`), ізоляцію `ANDROID_SERIAL`, повторне використання `xnuloader` та збір консольних логів (`logsave`). Потрібні Magisk/KernelSU root і Android `/data` на `device-mapper`. Перевірено на POCO F4 користувачем [@SunuWijaya](https://github.com/SunuWijaya) |
| Автономний dual boot | не перевірено | експериментальний порт dual boot на `boot_a` із `hakios-alioth` ([docs/munch/dualboot.md](docs/munch/dualboot.md), `LOADER_BOOTPART=1`); **не тестувався на залізі POCO F4** |
| Збереження даних | опційно | типовий RAM-запуск (меню 1) тримає все в ОЗП; DSU keep-data (меню 2, `userdata_gsi` HFS+) зберігає `/private/var` між перезавантаженнями без перерозмітки |

Супутні застосунки в комплекті або з підтримкою комплекту: [System Check](https://github.com/xiongnemo/ios-system-check),
[Map](https://github.com/xiongnemo/ios-map) і [LocalSend](https://github.com/localsend/localsend) (зібрані через
[ios-alioth-devtools](https://github.com/xiongnemo/ios-alioth-devtools)).

## Metal

Штатний фреймворк Metal від iOS залишається незмінним; під ним працює реалізація цього порту:

- **Пристрій.** Встановлені застосунки отримують `MTLDevice` із `/redwood/lib/libhakios.metal.dylib`: командні буфери,
  енкодери рендерингу й обчислень, буфери, текстури, IOSurface і drawable. Із `metal_plugin=1` штатний механізм виявлення
  Apple знаходить той самий драйвер.
- **Шейдери.** Байткод Metal AIR транслюється в Mesa NIR (`tools/mesa/metal/air`) і компілюється для Adreno 650 компілятором
  Mesa `ir3` із кешуванням результатів на диску.
- **Робота GPU.** Енкодери відтворюються через Gallium-драйвер `freedreno` із Mesa 25.0.7 (`/redwood/lib/libhakios.air.dylib`),
  малюючи тайлами в GMEM і передаючи команди через ядерний драйвер GPU.

Ключові оновлення Metal/GPU, перенесені з `hakios-alioth` і `hakios-thyme`:

- **`metal_fd_sync_prog=1` (увімкнено за замовчуванням):** очікує простою GPU перед викликами малювання зі зміною програми,
  що усуває зависання A650 через перекриття вершинного та фрагментного етапів (`metal_fd_sync_prog=0` вимикає).
- **`gpu_hang_forgive=1` (увімкнено за замовчуванням):** скидає завислий GPU приблизно через 2 с і дозволяє застосунку
  продовжити рендеринг.
- **`gpu_umem=1` (увімкнено за замовчуванням):** розміщує великі буфери GPU (`>= 1 MB` або поріг у КБ через `gpu_umem=K`)
  у пам'яті самого застосунку замість області ядра та збільшує адресний простір GPU на клієнта до 3,5 ГБ (`SPACE_TABLES=1800`).
- **`metal_split_zs=1` (увімкнено за замовчуванням):** підтримує окремі вкладення глибини та трафарету
  (`metal_split_zs=0` вимикає), а також записи AIR 1.8 bitcode і необов'язковий параметр семплювання `min_lod`.
- **Синхронізація IOSurface, змішування шарів і захист пам'яті:** синхронізація IOSurface у `HakiosMetalCA`, змішування
  шарів GPU `fb_applayer=0`, опційний облік/вивільнення пам'яті `gpu_ledger`, захист copy-on-write у `vm_map` та `vtfix`.

Усі перемикачі `metal_*` описано в [docs/boot-args.md](docs/boot-args.md).

## Ще не реалізовано

- **Композитор на Metal:** домашній екран за замовчуванням працює на OpenGL ES (`fb_compose=1` доступний як опція в
  `settings.txt`).
- **Глибокий сон:** вільні ядра перебувають у стані очікування, повноцінного призупинення системи ще немає. `sleep_census=1`
  журналює, що саме не дає телефону заснути.
- **USB до комп'ютера як iPhone:** образ із парним USB (`USB_IPHONE=mux`) спричиняв зависання або перезавантаження за
  кілька хвилин; комплекти збираються без нього.
- **Compute DSP (cDSP):** `cdsp=1` вимкнено за замовчуванням; `assemble.sh` підтримує опційний `CDSP=1`, а
  `devices/munch/kit/extract-cdsp.sh` зчитує `cdsp.*` і `fastrpc_shell_unsigned_3` з Android у режимі лише читання, але
  роботу cDSP на телефоні ще не перевірено.
- **Голосові дзвінки, SMS і Dual SIM:** мобільний інтернет працює на одній SIM (у RAM та DSU keep-data); дзвінки, SMS і
  `munch_dsds=1` ще не працюють або не протестовані.
- **Автономний dual boot із `boot_a`:** перенесено й перевірено збіркою, але **не перевірено на залізі POCO F4**
  ([docs/munch/dualboot.md](docs/munch/dualboot.md)).
- **AirDrop не підтримується.** Прошивка QCA6390 не має режиму моніторингу, тому протокол Apple AWDL реалізувати на ній
  неможливо. Користуйтеся [LocalSend](https://github.com/localsend/localsend) по Wi-Fi.
- **Face ID, Secure Enclave та сервіси Apple:** апаратної підтримки Secure Enclave і Face ID немає. Експериментальні
  опційні перехоплювачі Apple ID / App Store (`APPLEID=1`, [tools/appleid/README.md](tools/appleid/README.md)) працюють
  локально з приватним файлом пристрою `identity.json` (`munch_anisetted`, `munch_nacd`) для тестування на додатковому
  акаунті й не гарантують роботи з усіма сервісами Apple; жодних ключів, сертифікатів чи облікових даних у репозиторії немає.
- **Відомі візуальні недоліки:** панель музики на екрані блокування мерехтить (перезапуск MediaRemoteUI); під час швидкого
  руху може з'являтися лінія розриву кадру; фонова робота після блокування екрана може нагрівати малі ядра.

Примітка про ранні перезавантаження: збірки до коміту `23eb6c1` могли перезавантажуватися в Android через 6–12 с після
старту ядра (драйвер камери звільняв регістри відповідності SMMU). Виправлення пройшло 21 поспіль 5-хвилинний запуск.

## На якому телефоні ведеться розробка

Порт розробляється й тестується на одному телефоні, і частина параметрів поки що підігнана під нього, а не зчитується
динамічно з вашого пристрою:

| | |
|---|---|
| Модель | POCO F4, `22021211RG` (Global), `hwc=GLOBAL` |
| Пам'ять і сховище | 8 ГБ ОЗП, 256 ГБ UFS |
| Android на пристрої | HyperOS 4, порт проєкту Ki (ID) від `@lukzy_kyy` (не офіційна збірка Xiaomi для munch) |
| Орієнтир ядра Android | [`dumpcode404/xiaomi_sm8250_kernel_e404_fork`](https://github.com/dumpcode404/xiaomi_sm8250_kernel_e404_fork) |
| Прошивка модема | `2.5.1.c1-14.1-0324_0657_6488b87c` (версія baseband в Android) |
| `reserved-memory` | як у [`prebuilt/device-tree.dtb`](devices/munch/prebuilt/device-tree.dtb): `removed_region@80b00000` (розмір `0x5300000`), далі `pil_gpu_region@8681a000`, `pil_slpi_region@88c00000`, `pil_adsp_region@8bb00000`, `cont_splash_region@9c000000` серед інших |

Що наразі прив'язано до цього телефона:

- Ядру передається дерево пристрою цього телефона (`devices/munch/prebuilt/device-tree.dtb`) із зануленими серійним номером
  та ID чипа в парі з `prebuilt/SILICIUM_UEFI.fd` і `prebuilt/BootShim.bin`.
- Три драйвери завантажують прошивки за адресами `reserved-memory` цього телефона: `pil_gpu_region` (`0x8681a000`),
  `pil_slpi_region` (`0x88c00000`) та `pil_adsp_region` (`0x8bb00000`). Якщо ваша прошивка розміщує їх інакше, порівняйте
  свою через `adb shell ls /proc/device-tree/reserved-memory/` (root не потрібен).
- Кадровий буфер дисплея розміщено за адресою `0x9c000000` (`cont_splash_region`; 1080 × 2400, 4320 байтів на рядок).

## Як отримати готовий пакет для запуску

У [Releases](https://github.com/Akhdaa/hakios-munch/releases) доступний **munch kit**: попередньо зібране ядро,
користувацькі компоненти та Mu-Silicium UEFI (перша половина). Друга половина збирається на вашому комп'ютері з IPSW
Apple iOS 16.5 (6,2 ГБ) і прошивок вашого власного телефона (root, лише читання).

### Що потрібно

Linux або Windows із WSL, близько 20 ГБ вільного місця, доступ до інтернету та POCO F4 з розблокованим завантажувачем,
root і ввімкненим налагодженням по USB. Детальніше: [devices/munch/kit/README.md](devices/munch/kit/README.md#what-you-need).

1. Розпакуйте комплект, підключіть телефон в Android із увімкненим USB-налагодженням і запустіть `assemble.bat` (Windows із
   WSL) або `bash assemble.sh` (Linux). Спільні постійні кеші (`~/ipsw`, `~/fw-munch-dontshare`, `~/hakios-cache`)
   перевикористовуються автоматично під час повторного складання. Уже маєте IPSW iOS 16.5? Перетягніть файл на `assemble.bat`
   або у вікно під час запиту.
2. Запустіть `start.bat` у створеній теці `ios-munch`:
   - **Меню 1:** суворо RAM-завантаження (на накопичувач нічого не записується).
   - **Меню 2:** запуск з Android DSU (автоматично вмикає keep-data за наявності області даних; після кешування
     `dsu-binding.json` підтримує холодний запуск із fastboot).
   - **Меню 3–6:** стан DSU, встановлення, оновлення (виконайте один раз з Android після складання новішого комплекту) і
     видалення.
   - **Меню 7–9:** завантаження консольних логів (`logsave_rotate=4` за замовчуванням), редагування `settings.txt` або
     скидання локального `identity.json`.
3. Щоб повернутися в Android, утримуйте бічну кнопку дві секунди, вимкніть живлення і знову ввімкніть телефон.

| Тека | Призначення |
|---|---|
| `ios-munch/` | Пакет запуску: `start.bat` запускає iOS, `get-log.bat` збирає логи, `settings.txt` додає параметри запуску (приберіть `#` на початку необов'язкових рядків, щоб увімкнути їх). Містить файли Apple, прошивки вашого телефона, пароль Wi-Fi та приватні локальні `identity.json` / `dsu-binding.json`. |
| `munch-backups/` | Необов'язкові резервні копії розділів у форматі `.img` (лише читання, створюються за вашим запитом). Можуть містити IMEI, адреси та калібрування. |

Зберігайте обидві теки приватно.

### Із репозиторію без релізу

1. **Завантажити dev-збірку.** Увійдіть у GitHub, відкрийте успішний
   [запуск dev](https://github.com/Akhdaa/hakios-munch/actions/workflows/dev.yml) і завантажте артефакт `munch-dev`
   (`munch-kit-dev-<commit>.zip`, зберігається 14 днів). Розпакуйте та запустіть `assemble`, як описано вище.
2. **Зібрати комплект локально.** Встановіть пакети для збірки, `ldid`, 7-Zip із підтримкою APFS та Theos з
   `iPhoneOS16.5.sdk` (див. [.github/workflows/dev.yml](.github/workflows/dev.yml)), після чого виконайте
   `METAL=1 bash devices/munch/kit/build-kit.sh ../kit-out`.
3. **Зібрати кожну частину вручну.** Дотримуйтеся [devices/munch/README.md](devices/munch/README.md#what-you-need).

## Що є в репозиторії

| Шлях | Вміст |
|---|---|
| `devices/munch/` | Драйвери пристрою (дисплей, сенсор, камера, ліхтарик, модем, Wi-Fi, аудіо, Bluetooth), конфігурація, вихідний код платформи UEFI, хост-тести, скрипти прошивок/комплекту та експериментальний dual boot |
| `hakios-metal/` | Драйвер Metal для Adreno поверх ядерного драйвера GPU разом із хост-тестами |
| `userland/src/HakiosMetalCA.m` | Плагін CoreAnimation для рендерингу робочого столу через Metal |
| `drivers/`, `xnuloader/`, `xnu/`, `userland/`, `tools/` | Спільне дерево HakiOS зі змінами, потрібними для цього порту |

## Чого немає в цьому репозиторії

- Жодного файлу iOS (користувацький простір збирається з вашої власної копії IPSW iOS 16.5).
- Жодної прошивки Qualcomm або Xiaomi (знімається лише для читання з вашого власного телефона скриптами `pull-firmware.sh` / `extract-cdsp.sh`).
- Жодних серійних номерів, MAC-адрес, IMEI чи калібрувань сенсорів/модема (у `device-tree.dtb` серійний номер і ID чипа занулені).
- Жодних ключів, даних активації, облікових даних, приватного `identity.json` чи обходу DRM.
- Жодних записів у сховище телефона при типовому RAM-завантаженні.

Експериментальні режими, не перевірені поза типовим RAM/DSU-запуском: [tools/storage-boot](tools/storage-boot/README.md)
(файл у `/data`), [tools/ufs-boot](tools/ufs-boot/README.md) (розділ `darwin`) та автономний dual boot на `boot_a`
([docs/munch/dualboot.md](docs/munch/dualboot.md)).

## Збірка та запуск

```sh
make munch_defconfig DEVICE=munch
make kernel JOBS=12
(cd userland && GL=1 REST=1 ./build.sh)
./xl ramdisk userland/system.apfs      # один раз на сеанс завантажувача
XL_SECS=1800 ./xl run
```

Повний довідник параметрів завантаження: [docs/boot-args.md](docs/boot-args.md). Загальна документація HakiOS:
[docs/](docs/index.md). На Windows без WSL скрипт `tools/mk-winboot.sh` створює теку з `boot-ios.bat`.

## Документація

Документація та оновлення порту: [Telegram](https://t.me/dumpprojectpocof4).

## Подяки

[HakiOS](https://github.com/oosexgang/hakios-xnu-kernel) та його команді (порт ядра, завантажувач, спільні драйвери,
користувацький простір і `hakios-metal`), [xiongnemo/hakios-alioth](https://github.com/xiongnemo/hakios-alioth) (порт для
Redmi K40 / POCO F3), [SunuWijaya/hakios-xiaomi-munch](https://github.com/SunuWijaya/hakios-xiaomi-munch) (виправлення
мобільних даних/геолокації/cDSP для DSU keep-data та асинхронного підпису Apple ID),
[printlndarling/hakios-thyme](https://github.com/printlndarling/hakios-thyme) (синхронізація Metal IOSurface, `vm_map`,
`vtfix` і узгоджені частоти панелі), [dekefake/hackios-op8pro](https://github.com/dekefake/hackios-op8pro) (порт OnePlus 8
Pro: X55, MHI та Sahara),
[dumpcode404/xiaomi_sm8250_kernel_e404_fork](https://github.com/dumpcode404/xiaomi_sm8250_kernel_e404_fork) (орієнтир ядра
Android для POCO F4), [Mu-Silicium](https://github.com/Project-Silicium/Mu-Silicium) (UEFI), Mesa (`freedreno`, `ir3`),
відкритим релізам Apple (`xnu` та супутнім компонентам) і опублікованим вихідним кодам ядра Linux від Qualcomm та Xiaomi.

## Ліцензії

Патч до XNU та похідні від нього файли поширюються за ліцензією Apple Public Source License 2.0 ([LICENSE.APSL](LICENSE.APSL));
решта коду — під MIT ([LICENSE](LICENSE)), як зазначено в заголовках файлів. Сторонні компоненти: [NOTICE](NOTICE),
[THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md), [COMPLIANCE.md](COMPLIANCE.md). Що поширюється, а що ні:
[LEGAL.md](LEGAL.md). Це не є юридичною консультацією.

Це незалежний дослідницький проєкт, **не пов'язаний з Apple Inc. або Xiaomi та не схвалений ними**; «Darwin», «iPhone»,
«XNU», «Apple» і «POCO» згадано лише для опису того, з чим працює код. Якщо ви вважаєте, що файл тут порушує чиїсь права,
відкрийте issue, і його буде видалено.
