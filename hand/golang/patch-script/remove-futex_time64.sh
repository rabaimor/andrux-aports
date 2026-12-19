sed -e "s|@TERMUX_PREFIX@/etc|$TERMUX__PREFIX__ETC_DIR|" -e "s|@TERMUX_PREFIX@/var|$TERMUX__PREFIX__VAR_DIR|" -e "s|@TERMUX_PREFIX@/tmp|$TERMUX__PREFIX__TMP_DIR|" -e "s|@TERMUX_PREFIX@|$TERMUX_PREFIX|" \
	${TERMUX_SCRIPTDIR}/packages/golang/patch-script/remove-futex_time64.diff \
	| patch --silent -p1
