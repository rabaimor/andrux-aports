/* andrux: given by the compat library, libbionic-compat */
wchar_t* _Nullable wcswcs(const wchar_t* _Nonnull __haystack, const wchar_t* _Nonnull __needle);
#if defined(__USE_GNU)
wint_t fgetwc_unlocked(FILE* _Nonnull __fp);
wint_t getwc_unlocked(FILE* _Nonnull __fp);
wint_t getwchar_unlocked(void);
wint_t fputwc_unlocked(wchar_t __wc, FILE* _Nonnull __fp);
wint_t putwc_unlocked(wchar_t __wc, FILE* _Nonnull __fp);
wint_t putwchar_unlocked(wchar_t __wc);
wchar_t* _Nullable fgetws_unlocked(wchar_t* _Nonnull __buf, int __n, FILE* _Nonnull __fp);
int fputws_unlocked(const wchar_t* _Nonnull __s, FILE* _Nonnull __fp);
#endif
