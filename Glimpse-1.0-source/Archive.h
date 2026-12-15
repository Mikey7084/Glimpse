#include <stdint.h>
#include <stddef.h>
void *archive_read_new(void);
int archive_read_support_format_zip(void *);
int archive_read_open_filename(void *, const char *, size_t);
int archive_read_next_header(void *, void **);
int archive_read_free(void *);
const char *archive_entry_pathname(void *);
const char *archive_entry_symlink(void *);
const char *archive_entry_hardlink(void *);
unsigned int archive_entry_filetype(void *);
long archive_read_data(void *, void *, size_t);
