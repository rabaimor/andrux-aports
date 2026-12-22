/* andrux: the system's own folders, from the layout */
#undef _PATH_UTMP
#undef _PATH_WTMP
#undef _PATH_LASTLOG
#define _PATH_UTMP "@localstatedir@/run/utmp"
#define _PATH_WTMP "@localstatedir@/log/wtmp"
#define _PATH_LASTLOG "@localstatedir@/log/lastlog"

/* andrux: given by the compat library, libbionic-compat */
struct utmp* _Nullable getutid(const struct utmp* _Nonnull __entry);
struct utmp* _Nullable getutline(const struct utmp* _Nonnull __entry);
void updwtmp(const char* _Nonnull __path, const struct utmp* _Nonnull __entry);
