/* andrux: given by the compat library, libbionic-compat */
struct __sFILE;
struct group* _Nullable fgetgrent(struct __sFILE* _Nonnull __stream);
int putgrent(const struct group* _Nonnull __grp, struct __sFILE* _Nonnull __stream);
