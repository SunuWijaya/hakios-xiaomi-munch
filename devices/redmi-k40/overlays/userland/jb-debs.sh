#!/var/jb/bin/sh
# (2026-12-02) The packages this image brings (/redwood/jb-debs, build.sh JB_ROOT=1: NewTerm), installed into the prefix
# with dpkg if they are not there yet -- once, on the kept data volume; from then on apt has them like any other (an
# upgrade from their repository included). Each application installed is registered where it is (uicache), and
# LaunchServices takes it: on the kept volume the prefix is real files, not links into the image.
PATH=/var/jb/usr/bin:/var/jb/usr/sbin:/var/jb/bin:/var/jb/sbin:/usr/bin:/bin
# (12-03) the locale fallback for login shells, every boot (this image's, over what the kept prefix has)
mkdir -p /var/jb/etc/profile.d
cp /redwood/etc/jb-locale.sh /var/jb/etc/profile.d/hakios-locale.sh && chmod 644 /var/jb/etc/profile.d/hakios-locale.sh
# (and the terminal made Termux-like: the prompt "~ $", colours, a line on apt -- jb-termux.sh)
cp /redwood/etc/jb-termux.sh /var/jb/etc/profile.d/hakios-termux.sh && chmod 644 /var/jb/etc/profile.d/hakios-termux.sh
# ... and mobile's login shell a wrapper that sets it before bash starts (readline crashes at bash's start on a locale
# this iOS does not have: no startup file is read before it) -- /var/jb/usr/bin/hakios-shell, then the user database
if cp /redwood/etc/jb-shell.sh /var/jb/usr/bin/hakios-shell && chmod 755 /var/jb/usr/bin/hakios-shell; then
	grep -qx /var/jb/usr/bin/hakios-shell /var/jb/etc/shells 2>/dev/null || echo /var/jb/usr/bin/hakios-shell >> /var/jb/etc/shells
	sed -i -E '/^mobile:/s#:[^:]*$#:/var/jb/usr/bin/hakios-shell#' /var/jb/etc/master.passwd &&
		/var/jb/usr/sbin/pwd_mkdb -p /var/jb/etc/master.passwd && echo "jb-debs.sh: mobile's shell: hakios-shell (bash)"
fi
for deb in /redwood/jb-debs/*.deb; do
	[ -f "$deb" ] || continue
	pkg=$(dpkg-deb -f "$deb" Package)
	if dpkg-query -W -f '${Status}' "$pkg" 2>/dev/null | grep -q 'install ok installed'; then
		continue
	fi
	if dpkg -i "$deb"; then
		echo "jb-debs.sh: $pkg $(dpkg-deb -f "$deb" Version) installed"
		for app in $(dpkg -L "$pkg" | grep -E '^/var/jb/Applications/[^/]+\.app$'); do
			uicache -p "$app" && echo "jb-debs.sh: $app registered"
		done
	else
		echo "jb-debs.sh: $pkg did not install"
	fi
done
exit 0
