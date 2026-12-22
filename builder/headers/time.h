/* andrux: given by the compat library, libbionic-compat */
extern int getdate_err;
struct tm* _Nullable getdate(const char* _Nonnull __s);
#if defined(__USE_BSD) || defined(__USE_GNU)
int stime(const time_t* _Nonnull __t);
#endif
