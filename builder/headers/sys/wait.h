/* andrux: given by the compat library, libbionic-compat */
#if defined(__USE_BSD) || defined(__USE_GNU)
struct rusage;
pid_t wait3(int* _Nullable __status, int __options, struct rusage* _Nullable __rusage);
#endif
