/* Stand-in for wt.exe: records argv to verify the saved shell's launch. */
#include <stdio.h>
#include <stdlib.h>
int main(int argc, char **argv) {
    const char *path = getenv("CCLSH_TAB_TEST_LOG");
    FILE *out = path ? fopen(path, "wb") : NULL;
    if (!out) return 2;
    for (int i = 1; i < argc; i++) fprintf(out, "%s\n", argv[i]);
    return fclose(out) == 0 ? 0 : 3;
}
