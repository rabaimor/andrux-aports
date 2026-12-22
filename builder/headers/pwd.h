/* andrux: given by the compat library, libbionic-compat */
struct __sFILE;
struct passwd* _Nullable fgetpwent(struct __sFILE* _Nonnull __stream);
int putpwent(const struct passwd* _Nonnull __pwd, struct __sFILE* _Nonnull __stream);
