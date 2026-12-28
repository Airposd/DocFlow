// The macOS SDK ships libarchive but some Command Line Tools omit its headers.
#if __has_include(<archive.h>)
#include <archive.h>
#include <archive_entry.h>
#else
#include <sys/types.h>
struct archive;
struct archive_entry;
struct archive *archive_read_new(void);
int archive_read_support_format_zip(struct archive *);
int archive_read_open_memory(struct archive *, const void *, size_t);
int archive_read_next_header(struct archive *, struct archive_entry **);
const char *archive_entry_pathname(struct archive_entry *);
ssize_t archive_read_data(struct archive *, void *, size_t);
int archive_read_free(struct archive *);
#endif
