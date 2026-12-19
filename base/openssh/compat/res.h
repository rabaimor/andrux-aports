/* res.h: the one part of glibc's resolver state OpenSSH's
 * getrrsetbyname fallback reads, its options word and RES_INIT. Bionic keeps
 * that state private and offers res_init and res_query alone, which reach
 * Android's own resolver; with this, the fallback's own zeroed state makes it
 * call bionic's res_init, then res_query, and no OpenSSH source changes.
 * configure is told the struct is there, ac_cv_member_struct___res_state_retrans,
 * so it does not rename it. */
#ifndef RES_H
#define RES_H
struct __res_state {
	unsigned long options;
};
#ifndef RES_INIT
#define RES_INIT 0x00000001
#endif
#endif
