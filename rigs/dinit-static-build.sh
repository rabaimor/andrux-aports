set -e
cd /tmp/rs-static/dinit-st/dinit-0.23.0
T=/tmp/rs-static/ndkp/bin; API=$1
make clean >/dev/null 2>&1 || true; rm -f mconfig build/includes/mconfig.h
./configure --platform=Linux --prefix=/data/andrux/usr --sbindir=/data/andrux/usr/bin --mandir=/data/andrux/usr/share/man \
	--syscontrolsocket=/data/andrux/run/dinitctl --disable-shutdown --disable-utmpx --disable-strip --disable-capabilities \
	CXX="$T/aarch64-linux-android$API-clang++" CXX_FOR_BUILD=g++ CXXFLAGS_FOR_BUILD=-O2 CPPFLAGS_FOR_BUILD= LDFLAGS_FOR_BUILD= \
	CXXFLAGS="-Oz -fstack-protector-strong" \
	LDFLAGS="-Wl,-z,relro,-z,now -static -static-libstdc++ $(cat /w16/solo/build/andrux-seed/termux-packages/packages/libbionic-compat/wrap.flags) /tmp/rs-static/dinit-st/compatlib/libbionic-compat.a" >/dev/null
make -j3 >/dev/null
for f in src/dinit src/dinitctl src/dinit-check src/dinit-monitor; do file $f | cut -d, -f1-3; $T/llvm-readelf -d $f 2>&1 | grep -c NEEDED || true; ls -l $f | awk '{print $5}'; done
