/* andrux: given by the compat library, libbionic-compat */
#if defined(__USE_BSD) || defined(__USE_GNU)
int adjtime(const struct timeval* _Nullable __delta, struct timeval* _Nullable __old_delta);
#endif
