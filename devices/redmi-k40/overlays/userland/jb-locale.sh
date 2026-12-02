# (2026-12-03) /var/jb/etc/profile.d/hakios-locale.sh, put there at every boot by /redwood/etc/jb-debs.sh.
# This iOS has one C library locale: /usr/share/locale/UTF-8 (the character type). A terminal (NewTerm) passes the
# phone's language as LANG -- zh_CN.UTF-8, en_US.UTF-8 -- which setlocale() then does not find, and readline 8.2
# crashes on that (_rl_init_locale: strlen of setlocale's NULL; run 002653, NewTerm's "Session Ended"). So a locale
# that is not there is replaced by the one that is: characters as UTF-8, everything else C.
__hakios_loc=${LC_ALL:-${LC_CTYPE:-$LANG}}
case "$__hakios_loc" in
'' | C | POSIX | UTF-8) ;;
*)
	if [ ! -d "/usr/share/locale/$__hakios_loc" ]; then
		unset LC_ALL
		LANG=C
		LC_CTYPE=UTF-8
		export LANG LC_CTYPE
	fi
	;;
esac
unset __hakios_loc
