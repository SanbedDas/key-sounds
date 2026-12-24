// The Rust sounds (src/lib.rs) as Swift sees them.
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
size_t ks_count(void);
const uint8_t *ks_text(size_t set, size_t which, size_t *len);   // which: 0 id, 1 name, 2 note
bool ks_bell(size_t set);
size_t ks_render(size_t set, size_t kind, bool down, size_t variant, size_t take, double pitch, bool bell, float *out, size_t cap);
