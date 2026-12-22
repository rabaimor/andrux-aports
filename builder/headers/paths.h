/* andrux: the system's own folders, from the layout, in place of Android's,
 * and the rest of the names musl's paths.h has */
#undef _PATH_BSHELL
#undef _PATH_DEFPATH
#define _PATH_BSHELL "@bindir@/sh"
#define _PATH_DEFPATH "@localdir@/bin:@bindir@"
#define _PATH_STDPATH "@stdpath@"
#define _PATH_LASTLOG "@localstatedir@/log/lastlog"
#define _PATH_MAILDIR "@localstatedir@/mail"
#define _PATH_MAN "@datadir@/man"
#define _PATH_MNTTAB "@sysconfdir@/fstab"
#define _PATH_NOLOGIN "@sysconfdir@/nologin"
#define _PATH_SENDMAIL "@sbindir@/sendmail"
#define _PATH_SHADOW "@sysconfdir@/shadow"
#define _PATH_SHELLS "@sysconfdir@/shells"
#define _PATH_TMP "@tmpdir@/"
#define _PATH_UTMP "@localstatedir@/run/utmp"
#define _PATH_VARDB "@localstatedir@/lib/misc/"
#define _PATH_VARRUN "@localstatedir@/run/"
#define _PATH_VARTMP "@localstatedir@/tmp/"
#define _PATH_VI "@bindir@/vi"
#define _PATH_WTMP "@localstatedir@/log/wtmp"
