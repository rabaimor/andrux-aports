/* andrux: given by the compat library, libbionic-compat */
long a64l(const char* _Nonnull __s);
char* _Nonnull l64a(long __value);
#if defined(__USE_BSD) || defined(__USE_GNU)
char* _Nonnull ecvt(double __value, int __digits, int* _Nonnull __point, int* _Nonnull __sign);
char* _Nonnull fcvt(double __value, int __digits, int* _Nonnull __point, int* _Nonnull __sign);
char* _Nonnull gcvt(double __value, int __digits, char* _Nonnull __buf);
void* _Nullable valloc(size_t __size);
#endif
#if defined(__USE_GNU)
char* _Nullable secure_getenv(const char* _Nonnull __name);
#endif
