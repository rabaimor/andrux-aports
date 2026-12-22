/* andrux: given by the compat library, libbionic-compat */
#if defined(__USE_BSD) || defined(__USE_GNU)
void explicit_bzero(void* _Nonnull __ptr, size_t __n);
#endif
#if defined(__USE_GNU)
int strverscmp(const char* _Nonnull __lhs, const char* _Nonnull __rhs);
#endif
