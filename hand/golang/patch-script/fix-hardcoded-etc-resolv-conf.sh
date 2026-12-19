for f in src/net/conf_android.go src/net/dnsclient_android.go; do
	if [ -e "${f}" ]; then
		termux_error_exit "file ${f} already exists."
	fi
done

cp -T src/net/conf.go src/net/conf_android.go
cp -T src/net/dnsclient_unix.go src/net/dnsclient_android.go

sed -e "s|@TERMUX_PREFIX@/etc|$TERMUX__PREFIX__ETC_DIR|" -e "s|@TERMUX_PREFIX@/var|$TERMUX__PREFIX__VAR_DIR|" -e "s|@TERMUX_PREFIX@/tmp|$TERMUX__PREFIX__TMP_DIR|" -e "s|@TERMUX_PREFIX@|$TERMUX_PREFIX|" \
	${TERMUX_SCRIPTDIR}/packages/golang/patch-script/fix-hardcoded-etc-resolv-conf.diff \
	| patch --silent -p1
