/* andrux: given by the compat library, libbionic-compat */
int ether_line(const char* _Nonnull __line, struct ether_addr* _Nonnull __addr, char* _Nonnull __hostname);
int ether_ntohost(char* _Nonnull __hostname, const struct ether_addr* _Nonnull __addr);
int ether_hostton(const char* _Nonnull __hostname, struct ether_addr* _Nonnull __addr);
