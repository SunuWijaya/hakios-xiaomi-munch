#!/var/jb/bin/sh
# (2026-12-02) The packages this image brings (/redwood/jb-debs, build.sh JB_ROOT=1: NewTerm), installed into the prefix
# with dpkg if they are not there yet -- once, on the kept data volume; from then on apt has them like any other (an
# upgrade from their repository included). Each application installed is registered where it is (uicache), and
# LaunchServices takes it: on the kept volume the prefix is real files, not links into the image.
PATH=/var/jb/usr/bin:/var/jb/usr/sbin:/var/jb/bin:/var/jb/sbin:/usr/bin:/bin
# (12-03) the locale fallback for login shells, every boot (this image's, over what the kept prefix has)
mkdir -p /var/jb/etc/profile.d
cp /redwood/etc/jb-locale.sh /var/jb/etc/profile.d/hakios-locale.sh && chmod 644 /var/jb/etc/profile.d/hakios-locale.sh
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
