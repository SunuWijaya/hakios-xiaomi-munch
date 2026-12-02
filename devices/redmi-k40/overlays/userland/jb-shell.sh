#!/var/jb/bin/sh
# (2026-12-03) /var/jb/usr/bin/hakios-shell, mobile's login shell in the prefix (jb-debs.sh puts it there and in
# /var/jb/etc/master.passwd at every boot): bash, started with a locale this iOS has. A terminal (NewTerm) passes the
# phone's language as LANG; this iOS has only /usr/share/locale/UTF-8, and readline 8.2 crashes at bash's very start
# on a locale setlocale() cannot find (run 010908: before any startup file, ~/.bashrc and profile.d alike). This
# runs first, in sh (no readline), so bash starts with LANG=C LC_CTYPE=UTF-8 in that case.
. /var/jb/etc/profile.d/hakios-locale.sh
exec /var/jb/usr/bin/bash --login "$@"
