# (2026-12-03) /var/jb/etc/profile.d/hakios-termux.sh, put there at every boot by /redwood/etc/jb-debs.sh: the
# phone's terminal (NewTerm, bash) made to feel like Termux, as the owner asked -- a short coloured prompt "~ $",
# colours, the window's size followed, and a line on how packages come. For interactive bash only.
[ -n "$BASH_VERSION" ] || return 0
case $- in *i*) ;; *) return 0 ;; esac
# login chdirs into the home, /var/jb/var/mobile, which getcwd() spells /private/var/...: "~" again
if [ -n "$HOME" ] && [ -d "$HOME" ] && [ "$PWD" -ef "$HOME" ] && [ "$PWD" != "$HOME" ]; then
	cd "$HOME" || true
fi
# (the size NewTerm gives after bash started -- its first prompt was drawn twice, the long one cut at the edge)
shopt -s checkwinsize
PS1='\[\e[1;32m\]\w\[\e[0m\] \$ '
alias ls='ls --color=auto' ll='ls -l --color=auto' la='ls -la --color=auto' grep='grep --color=auto'
export CLICOLOR=1
if [ -z "$HAKIOS_WELCOMED" ]; then
	export HAKIOS_WELCOMED=1
	printf '\033[1mThe K40'"'"'s terminal\033[0m: bash and the Procursus packages in /var/jb.\n'
	printf '  apt update            the package lists\n'
	printf '  apt search WORD       find a package\n'
	printf '  apt install PACKAGE   install one (it stays: the data volume is kept)\n\n'
fi
