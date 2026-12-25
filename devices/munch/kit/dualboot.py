#!/usr/bin/env python3
"""Starting iOS without a computer (the dual boot, docs/munch-dualboot.md): what this package can do for it.

  dualboot.py [status]      what the phone and this package have (reads only)
  dualboot.py make          backs up boot_a (once), builds boot_a-dualboot.img from that backup and this package's
                            kernel and root disk, checks it, and puts it on the phone (/sdcard/Documents/iOSBoot/)
    --args "k=v ..."        more kernel arguments, for every untethered start
    --dry-run               no write to the phone: says what it would do
  common: --adb PATH (default: adb on PATH), --serial SERIAL

Writing boot_a is the iOS Boot app's job (https://github.com/xiongnemo/alioth-boot-switch/releases): it checks that
the image was built from its backup and that boot_a is still that backup, writes, and reads back. Its backup is this
script's backup: the same files, made the same way. Then the app's Start iOS restarts the phone into iOS once; a plain
restart is Android, and shutting down or restarting iOS gives Android again.

Needs: the phone in Android with root (Magisk/KernelSU) and USB debugging, slot a, the package's DSU installed (dsu
install: the system image comes from there), python3. Windows: dualboot.bat runs this in WSL with the package's
adb.exe. Nothing here writes a partition.

For munch the bundle starts the DSU's system image read-only in RAM (dsu_boot=1, iOS's data in RAM); kept data needs
the PC's DSU binding and verification, so the dual boot does not use it yet. The package's layout here is munch's:
run-payload.bin and settings.txt beside this script, the tools in dualboot/.
"""
import argparse, hashlib, json, os, platform, re, shlex, struct, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
DB = os.path.join(HERE, 'dualboot')
PHONE_DIR = '/sdcard/Documents/iOSBoot'
PART = '/dev/block/by-name/boot_a'
BACKUP = PHONE_DIR + '/boot_a-original.img'
CODE0 = bytes.fromhex('10000014')          # boot_a's kernel word 0 with the tail: "b 0x40"
APP = 'https://github.com/xiongnemo/alioth-boot-switch/releases'
LAUNCHER_KEYS = re.compile(r'^(?:epoch|apps_token|apps_url|wifi_mac|dsu_\w+|ufs(?:_\w+)?|root_apfs|var_store|'
                           r'var_hfs(?:_new)?|rd|munch_passcode)$')

ap = argparse.ArgumentParser(add_help=True)
ap.add_argument('command', nargs='?', default='status', choices=('status', 'make'))
ap.add_argument('--adb', default='adb')
ap.add_argument('--serial')
ap.add_argument('--args', default='')
ap.add_argument('--dry-run', action='store_true')
a = ap.parse_args()


def say(s=''):
    print(s, flush=True)


def die(s):
    print('dualboot: ' + s, file=sys.stderr, flush=True)
    sys.exit(1)


# (WSL with Windows' adb.exe: local paths go to it as Windows paths)
WIN_ADB = a.adb.lower().endswith('.exe') and 'microsoft' in platform.uname().release.lower()


def local(path):
    if not WIN_ADB:
        return path
    # (the folder's: WSL 1's wslpath -w takes only a path that exists, and a pull's target does not yet)
    d, name = os.path.split(os.path.abspath(path))
    r = subprocess.run(['wslpath', '-w', d], capture_output=True, text=True)
    if r.returncode != 0 or not r.stdout.strip():
        die('this folder has no Windows path (adb.exe cannot use it): ' + d)
    return r.stdout.strip().rstrip('\\') + '\\' + name


def adb(args, timeout=120, check=True):
    cmd = [a.adb] + (['-s', a.serial] if a.serial else []) + args
    try:
        r = subprocess.run(cmd, capture_output=True, timeout=timeout)
    except FileNotFoundError:
        die('adb not found (%s)' % a.adb)
    except subprocess.TimeoutExpired:
        die('adb timed out: ' + ' '.join(args))
    out = r.stdout.decode('utf-8', 'replace').replace('\r\n', '\n')
    if check and r.returncode != 0:
        die('adb failed: ' + ' '.join(args) + '\n' + out + r.stderr.decode('utf-8', 'replace'))
    return out


def su(cmd, timeout=120, check=True):
    """a root shell command on the phone; its output (exit status: check)"""
    out = adb(['shell', 'su -c ' + shlex.quote(cmd + '; echo "#rc=$?"')], timeout, check=False)
    m = re.search(r'#rc=(\d+)\s*$', out)
    if m is None:
        die('su did not answer (did Magisk or KernelSU refuse?): ' + cmd + '\n' + out)
    body = out[:m.start()]
    if check and m.group(1) != '0':
        die('a command failed on the phone: ' + cmd + '\n' + body)
    return body


def write(cmd, what):
    """a command that writes on the phone (never a partition): skipped with --dry-run"""
    if a.dry_run:
        say('  [dry run] not done: ' + what)
        return ''
    return su(cmd, 600)


def sha_file(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for b in iter(lambda: f.read(16 << 20), b''):
            h.update(b)
    return h.hexdigest()


def sha_phone(path, length=None):
    cmd = ('sha256sum ' + path) if length is None else \
        'dd if=%s bs=4096 count=%d 2>/dev/null | head -c %d | sha256sum' % (path, (length + 4095) // 4096, length)
    s = su(cmd, 600).split()
    if not s or not re.fullmatch(r'[0-9a-f]{64}', s[0]):
        die('no SHA-256 from: ' + cmd)
    return s[0]


def exists_phone(path):
    return su('[ -f %s ] && echo yes; true' % path).strip() == 'yes'


# ---- the phone ----

def phone_facts():
    if adb(['get-state'], 15, check=False).strip() != 'device':
        die('no phone: connect it in Android with USB debugging on')
    model = adb(['shell', 'getprop', 'ro.product.device']).strip()
    if model != 'munch':
        die('the connected phone is "%s", not a POCO F4 (munch)' % model)
    if su('id -u', check=False).strip() != '0':
        die('no root in Android: allow "Shell" when Magisk or KernelSU asks')
    # (after a restart the shared storage stays locked until the phone is unlocked once: no /sdcard/Documents then)
    if su('[ -d /sdcard/Android ] && echo yes; true').strip() != 'yes':
        die('the phone\'s storage is still locked: unlock the phone once, then run this again')
    part = su('if [ -e /dev/block/by-name/boot_a ]; then readlink -f /dev/block/by-name/boot_a; '
              'else readlink -f /dev/block/bootdevice/by-name/boot_a; fi', check=False).strip()
    if not part:
        die('no boot_a partition on Android')
    f = {'slot': adb(['shell', 'getprop ro.boot.slot_suffix']).strip(), 'part': part}
    lines = [l.strip() for l in su('gsi_tool status 2>&1; true', 60).splitlines() if l.strip()]
    f['dsu_lines'] = lines
    sizes = {}
    files = {'system_gsi': [], 'userdata_gsi': []}
    for l in su('find /data/gsi/dsu -name "*_gsi.img*" -type f -exec stat -c "%s %n" {} + 2>/dev/null; true', 60).splitlines():
        m = re.match(r'^(\d+)\s+(\S*/(system_gsi|userdata_gsi)\.img(?:\.(\d+))?)$', l.strip())
        if m:
            size, path, name, number = int(m.group(1)), m.group(2), m.group(3), m.group(4)
            sizes[name] = sizes.get(name, 0) + size
            files[name].append((int(number) if number is not None else -1, path, size))
    f['dsu_sizes'] = sizes
    f['dsu_files'] = files
    head = su('dd if=%s bs=4096 count=2 2>/dev/null | od -An -tx1 -v -N 4100 | tr -d " \\n"' % shlex.quote(part))
    f['magic'] = bytes.fromhex(head[:16]) if len(head) >= 16 else b''
    f['tail'] = len(head) >= 8200 and bytes.fromhex(head[8192:8200]) == CODE0
    f['backup'] = exists_phone(BACKUP) and exists_phone(BACKUP + '.sha256')
    return f


def dsu_state(f):
    """'ready' (installed, system_gsi there), or why not"""
    lines, sizes = f['dsu_lines'], f['dsu_sizes']
    if 'running' in lines:
        return 'Android is running a DSU'
    if 'installed' not in lines:
        return 'no DSU installed (first install-dsu.bat: iOS\'s system image comes from there)'
    if 'system_gsi' not in sizes:
        return ('gsid lists a DSU but /data/gsi/dsu holds no system_gsi image: remove the DSU and '
                'install it again')
    return 'ready'


def package_image():
    path = os.path.join(HERE, 'system.apfs')
    if not os.path.isfile(path):
        die('this package has no system.apfs: assemble it again with a newer kit')
    return path, sha_file(path), os.path.getsize(path)


def package_check(f):
    """the DSU's system_gsi against this package's system.apfs (SHA-256)"""
    path, want, length = package_image()
    entries = f['dsu_files'].get('system_gsi', [])
    base = [e for e in entries if e[0] == -1]
    chosen = base if base else sorted(entries, key=lambda e: e[0])
    paths = [e[1] for e in chosen]
    total = sum(e[2] for e in chosen)
    if not paths:
        return '(no system_gsi image files under /data/gsi/dsu: install-dsu.bat first)'
    if total < length:
        die('the DSU\'s system image is smaller than this package\'s: run update-dsu.bat / dsu update first')
    got = su('cat %s | head -c %d | sha256sum' % (' '.join(shlex.quote(p) for p in paths), length), 600).split()
    if not got or not re.fullmatch(r'[0-9a-f]{64}', got[0]):
        die('no SHA-256 from the DSU system image')
    if got[0] != want:
        die('the DSU holds another package\'s system image (SHA-256 %s..., not this package\'s %s...): '
            'run update-dsu.bat / dsu update first' % (got[0][:16], want[:16]))
    return 'the DSU holds this package\'s system image (SHA-256 %s...)' % want[:16]


# ---- the iOS bundle: the package's payload for the read-only DSU boot in RAM ----

def read_settings():
    words = []
    try:
        for raw in open(os.path.join(HERE, 'settings.txt'), encoding='utf-8-sig'):
            for w in raw.split('#', 1)[0].split():
                if not re.fullmatch(r'[A-Za-z0-9_.]+=[\x21-\x7e]*', w):
                    say('settings.txt: "%s" is not KEY=VALUE: not used' % w)
                    continue
                key = w.split('=', 1)[0]
                if LAUNCHER_KEYS.match(key):
                    say('settings.txt: %s is set by the launcher itself: not used' % key)
                    continue
                words = [s for s in words if s.split('=', 1)[0] != key] + [w]
    except OSError:
        pass
    return words


def make_bundle(src, out):
    data = open(src, 'rb').read()
    if data[:4] != b'XNUP' or struct.unpack_from('<I', data, 4)[0] != len(data) - 8:
        die('run-payload.bin: not an XNUP payload')
    settings = read_settings()
    body, off, found, ended, line_out, version_len = b'', 8, False, False, '', 0
    while off + 24 <= len(data):
        name = data[off:off + 16].rstrip(b'\0')
        length, reserved = struct.unpack_from('<II', data, off + 16)
        if not name:
            body += b'\0' * 24
            ended = True
            break
        padded = length + (-length % 16)
        if name == b'kernel.ver':
            version_len = length - 1
        if name == b'cmdline':
            found = True
            line = data[off + 24:off + 23 + length].decode()
            # (no epoch=: the loader gives iOS the phone's own clock, /chosen boot-epoch; no apps_token: no computer
            # sends apps to an untethered start)
            line = re.sub(r'(?<!\S)(epoch|apps_url|apps_token)=\S+', '', line)
            words = [w for w in line.split()
                     if not re.match(r'(dsu_\w+|ufs(?:_\w+)?|root_apfs|var_store|var_hfs(?:_new)?|rd)=', w)]
            words.append('dsu_boot=1')
            for e in settings:
                words = [w for w in words if w.split('=', 1)[0] != e.split('=', 1)[0]] + [e]
            extra = a.args.split()
            for e in extra:
                if not re.fullmatch(r'[A-Za-z0-9_.]+=[\x21-\x7e]*', e):
                    die('--args: "%s" is not KEY=VALUE (letters, digits and signs, no spaces)' % e)
                if LAUNCHER_KEYS.match(e.split('=', 1)[0]):
                    die('--args: %s is set by the launcher or the DSU boot' % e.split('=', 1)[0])
                words = [w for w in words if w.split('=', 1)[0] != e.split('=', 1)[0]] + [e]
            c = ' '.join(words).encode() + b'\0'
            if len(c) - 1 > 1022 or 160 + version_len + len(c) - 1 > 1022:
                die('the kernel arguments are %d bytes, too long: take some settings out' % (len(c) - 1))
            line_out = c[:-1].decode()
            body += data[off:off + 16] + struct.pack('<II', len(c), reserved) + c + b'\0' * (-len(c) % 16)
        else:
            body += data[off:off + 24 + padded]
        off += 24 + padded
    if not (found and ended):
        die('run-payload.bin: no command line or terminator')
    open(out, 'wb').write(struct.pack('<II', 0x50554E58, len(body)) + body)
    return line_out, settings


def need(name):
    p = os.path.join(DB, name)
    if not os.path.isfile(p):
        die('this package has no dualboot/%s: assemble it again with a newer kit' % name)
    return p


def status():
    f = phone_facts()
    say('slot: ' + f['slot'] + ('' if f['slot'] == '_a' else ' (the dual boot is on slot a only)'))
    d = dsu_state(f)
    say('DSU: ' + ('installed' if d == 'ready' else d)
        + ('' if 'disabled' in f['dsu_lines'] or d != 'ready'
           else ' (enabled for Android\'s next start: make turns it off first)'))
    if d == 'ready':
        say(package_check(f))
    say('boot_a: ' + ('holds the dual boot already' if f['tail']
                      else 'as it was (Android\'s boot image)' if f['magic'] == b'ANDROID!'
                      else 'not an Android boot image?'))
    say('the iOS Boot backup: ' + (BACKUP if f['backup'] else 'none yet'))
    img = os.path.join(DB, 'boot_a-dualboot.img')
    man = os.path.join(DB, 'boot_a-dualboot.json')
    if os.path.isfile(img) and os.path.isfile(man):
        m = json.load(open(man))
        say('the last image made: ' + img + ', iOS bundle "' + m['bundle']['label'] + '"')
    missing = [n for n in ('loader-bootpart.efi', 'tail.bin', 'SILICIUM_UEFI.fd', 'mkdualboot.py', 'check.py')
               if not os.path.isfile(os.path.join(DB, n))]
    say('this package: ' + ('can build the dual-boot image' if not missing
                            else 'lacks ' + ', '.join(missing) + ' (assemble it again with a newer kit)'))


def make():
    tools = {n: need(n) for n in ('loader-bootpart.efi', 'tail.bin', 'SILICIUM_UEFI.fd', 'mkdualboot.py', 'check.py')}
    payload = os.path.join(HERE, 'run-payload.bin')
    if not os.path.isfile(payload):
        die('this package has no run-payload.bin')
    package_image()
    say('== the phone')
    f = phone_facts()
    if f['slot'] != '_a':
        die('Android runs from slot %s: the dual boot is in boot_a only' % f['slot'])
    d = dsu_state(f)
    if d != 'ready':
        die(d)
    if 'enabled' in f['dsu_lines']:
        say('the DSU is set to start at Android\'s next boot: turning that off (gsi_tool disable)')
        write('gsi_tool disable', 'gsi_tool disable')
    say(package_check(f))
    say('iOS\'s data: in RAM (the system image from the DSU; kept data needs the PC\'s bind and verify)')
    part = f['part']

    say('== the backup of boot_a (the iOS Boot app\'s)')
    if not f['backup']:
        if f['magic'] != b'ANDROID!':
            die('boot_a does not start with ANDROID!: no backup')
        if f['tail']:
            die('boot_a holds the dual boot but there is no backup: write your own copy of the original back first '
                '(fastboot flash boot_a it), then run this again')
        # (iOS Boot's backup(): a copy, both SHA-256s equal, the sum beside it, then the name; a failed copy removed)
        write('{ mkdir -p %s && dd if=%s of=%s.tmp bs=4M 2>/dev/null && a=$(sha256sum %s.tmp | cut -d" " -f1) && '
              'b=$(sha256sum %s | cut -d" " -f1) && [ "$a" = "$b" ] && echo $a > %s.sha256 && mv %s.tmp %s; } '
              '|| { rm -f %s.tmp; false; }'
              % (PHONE_DIR, part, BACKUP, BACKUP, part, BACKUP, BACKUP, BACKUP, BACKUP),
              'copy boot_a to ' + BACKUP)
        if a.dry_run:
            say('(dry run: without the backup no image can be built; stopping here)')
            return
    saved = su('cat %s.sha256' % BACKUP).split()[0]
    if sha_phone(BACKUP) != saved:
        die('the backup on the phone no longer matches its saved SHA-256: it is damaged')
    now = sha_phone(part)
    say('backup: ' + BACKUP + ' (SHA-256 ' + saved[:16] + '...)')
    os.makedirs(DB, exist_ok=True)
    mine = os.path.join(DB, 'boot_a-original.img')
    if not (os.path.isfile(mine) and sha_file(mine) == saved):
        say('pulling it to this computer...')
        adb(['pull', BACKUP, local(mine)], 600)
        if sha_file(mine) != saved:
            die('the pulled backup\'s SHA-256 is wrong')

    say('== the iOS bundle')
    bundle = os.path.join(DB, 'ios-payload.bin')
    line, settings = make_bundle(payload, bundle)
    if settings:
        say('settings (settings.txt): ' + ' '.join(settings))
    mac = re.search(r'(?<!\S)wifi_mac=\S+', line)
    say('kernel arguments: ' + (line.replace(mac.group(0), 'wifi_mac=<this phone>') if mac else line))
    label = time.strftime('munch kit %m%d-%H%M')

    say('== the dual-boot image')
    img, man = os.path.join(DB, 'boot_a-dualboot.img'), os.path.join(DB, 'boot_a-dualboot.json')
    py = sys.executable or 'python3'
    r = subprocess.run([py, tools['mkdualboot.py'], '--boot', mine, '--fd', tools['SILICIUM_UEFI.fd'], '--loader',
                        tools['loader-bootpart.efi'], '--tail', tools['tail.bin'], '--bundle', bundle, '--label', label,
                        '-o', img, '--manifest', man])
    os.remove(bundle)
    if r.returncode != 0:
        die('mkdualboot.py failed')
    r = subprocess.run([py, tools['check.py'], img, '--stock', mine, '--fd', tools['SILICIUM_UEFI.fd'], '--loader',
                        tools['loader-bootpart.efi'], '--tail', tools['tail.bin']], capture_output=True, text=True)
    open(os.path.join(DB, 'boot_a-dualboot.check'), 'w').write(r.stdout + r.stderr)
    if r.returncode != 0:
        say(r.stdout[-2000:] + r.stderr[-2000:])
        die('check.py failed: the image does not go to the phone')
    m = json.load(open(man))
    say('image: ' + img + ' (SHA-256 ' + m['output']['sha256'][:16] + '...); check.py passed')
    # what iOS Boot's Install will do with it
    b = m['bundle']['offset']
    if now == saved:
        will = 'first install: "Install the dual boot" writes the whole image'
    elif f['tail'] and sha_phone(part, b) == hashlib.sha256(open(img, 'rb').read(b)).hexdigest():
        will = 'boot_a holds this same dual boot: only the iOS bundle changes'
    else:
        will = ('boot_a is now neither the backup nor this image\'s Android part: "Restore boot_a" in iOS Boot first, '
                'then "Install the dual boot" (if Magisk or a system update changed boot_a: rename the backup on the '
                'phone and run this again, for a backup of boot_a as it is now)')

    say('== to the phone')
    if a.dry_run:
        say('  [dry run] not done: adb push of the image and manifest to ' + PHONE_DIR)
    else:
        adb(['push', local(img), PHONE_DIR + '/boot_a-dualboot.img'], 900)
        adb(['push', local(man), PHONE_DIR + '/boot_a-dualboot.json'], 60)
        if sha_phone(PHONE_DIR + '/boot_a-dualboot.img') != m['output']['sha256']:
            die('the image on the phone has the wrong SHA-256: run this again')
        say(PHONE_DIR + '/boot_a-dualboot.img, .json (SHA-256 checked)')
    say()
    say('Next, on the phone:')
    say('  1. install iOS Boot (0.4 or newer): ' + APP)
    say('  2. ' + will)
    say('  3. "Start iOS": one restart into iOS. A plain restart is Android; shutting down or restarting iOS gives '
        'Android again.')
    say('Undo: "Restore boot_a" in iOS Boot, or fastboot flash boot_a ' + mine)


status() if a.command == 'status' else make()
