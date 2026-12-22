/* andrux: as glibc and musl have them */
#define IFTODT(mode) (((mode) & 0170000) >> 12)
#define DTTOIF(type) ((type) << 12)

/* andrux: given by the compat library, libbionic-compat */
#if defined(__USE_BSD) || defined(__USE_GNU)
int getdents(int __fd, struct dirent* _Nonnull __buf, size_t __n);
#endif
ssize_t posix_getdents(int __fd, void* _Nonnull __buf, size_t __n, int __flags);
#if defined(__USE_GNU)
int versionsort(const struct dirent* _Nonnull * _Nonnull __lhs, const struct dirent* _Nonnull * _Nonnull __rhs);
#endif
