# Alpine's profile-bashrc.sh (aports main/bash), as etc/profile.d/00-bashrc.sh; its
# paths the layout's, the tree's sh for Alpine's /bin/sh
if [ -n "$BASH_VERSION" ] && [ "$BASH" != "@TERMUX_PREFIX@/bin/sh" ]; then
	# if we're bash (and not /bin/sh bash), also source the bashrc
	# by default, bash sources the bashrc for non-login,
	# and only /etc/profile on login (-l). so, make it do both on login.
	# this ensures that login-shell bash (e.g. -bash or bash -l) still sources the
	# system bashrc, which e.g. loads bash-completion
	. @TERMUX_PREFIX@/etc/bash/bashrc
fi
