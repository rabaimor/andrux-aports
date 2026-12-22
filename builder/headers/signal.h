/* andrux: given by the compat library, libbionic-compat */
sighandler_t _Nonnull bsd_signal(int __signal, sighandler_t _Nullable __handler);
#if defined(__USE_GNU)
int sigandset(sigset_t* _Nonnull __set, const sigset_t* _Nonnull __lhs, const sigset_t* _Nonnull __rhs);
int sigorset(sigset_t* _Nonnull __set, const sigset_t* _Nonnull __lhs, const sigset_t* _Nonnull __rhs);
int sigisemptyset(const sigset_t* _Nonnull __set);
#endif
