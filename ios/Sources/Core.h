#include <stddef.h>
#include <stdint.h>
uint8_t *gat_prepare(const uint8_t *data, size_t len, size_t *out_len);
void gat_free_bytes(uint8_t *p, size_t len);
char *gat_change(const char *account, const char *password, const uint8_t *image, size_t len);
char *gat_captcha(uint64_t handle, const char *answer);
void gat_cancel(uint64_t handle);
void gat_free_string(char *p);
