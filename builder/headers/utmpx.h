/* andrux: given by the compat library, libbionic-compat */
int utmpxname(const char* _Nonnull __path);
void updwtmpx(const char* _Nonnull __path, const struct utmpx* _Nonnull __entry);
