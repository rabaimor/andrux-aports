/* andrux: given by the compat library, libbionic-compat */
#if defined(__USE_BSD) || defined(__USE_GNU)
int getservbyname_r(const char* _Nonnull __name, const char* _Nullable __proto, struct servent* _Nonnull __entry, char* _Nonnull __buf, size_t __n, struct servent* _Nullable * _Nonnull __result);
int getservbyport_r(int __port, const char* _Nullable __proto, struct servent* _Nonnull __entry, char* _Nonnull __buf, size_t __n, struct servent* _Nullable * _Nonnull __result);
#endif
