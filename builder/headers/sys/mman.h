/* andrux: given by the compat library, libbionic-compat */
int shm_open(const char* _Nonnull __name, int __flags, mode_t __mode);
int shm_unlink(const char* _Nonnull __name);
#if defined(__USE_GNU)
int remap_file_pages(void* _Nonnull __addr, size_t __size, int __prot, size_t __page_offset, int __flags);
#endif
