#import "navigation.h"
#include <termios.h>
#include <unistd.h>
#include <poll.h>
#include <stdlib.h>
#include <string.h>
#include <signal.h>
#include <errno.h>

char *readNavigationCommand(void) {
    struct termios original, mode;
    if (tcgetattr(STDIN_FILENO, &original)) return NULL;
    mode = original;
    mode.c_lflag &= ~(ICANON | ECHO | ISIG);
    mode.c_cc[VMIN] = 1;
    mode.c_cc[VTIME] = 0;
    if (tcsetattr(STDIN_FILENO, TCSANOW, &mode)) return NULL;
    size_t size = 0, capacity = 128;
    char *line = malloc(capacity);
    char *result = NULL;
    int interrupt = 0;
    if (!line) goto done;
    for (;;) {
        unsigned char c;
        ssize_t n = read(STDIN_FILENO, &c, 1);
        if (n <= 0) { if (n < 0 && errno == EINTR) continue; break; }
        if (c == 3 || c == 4) { interrupt = c == 3; break; }
        if (c == '\r' || c == '\n') {
            line[size] = 0; result = line; line = NULL;
            (void)write(STDOUT_FILENO, "\n", 1); break;
        }
        if (c == 27) {
            unsigned char seq[2];
            struct pollfd p = { .fd = STDIN_FILENO, .events = POLLIN };
            if (poll(&p, 1, 50) > 0 && read(STDIN_FILENO, &seq[0], 1) == 1 &&
                poll(&p, 1, 50) > 0 && read(STDIN_FILENO, &seq[1], 1) == 1 &&
                !size && seq[0] == '[' && (seq[1] == 'A' || seq[1] == 'B')) {
                result = strdup(seq[1] == 'A' ? "UP" : "DOWN");
                (void)write(STDOUT_FILENO, "\n", 1); break;
            }
            continue;
        }
        if (c == 127 || c == 8) {
            if (size) {
                do { size--; } while (size && ((unsigned char)line[size] & 0xc0) == 0x80);
                (void)write(STDOUT_FILENO, "\b \b", 3);
            }
            continue;
        }
        if (c < 32 || size >= 4095) continue;
        if (size + 1 >= capacity) {
            capacity *= 2;
            char *grown = realloc(line, capacity);
            if (!grown) break;
            line = grown;
        }
        line[size++] = (char)c;
        (void)write(STDOUT_FILENO, &c, 1);
    }
done:
    free(line);
    tcsetattr(STDIN_FILENO, TCSANOW, &original);
    if (interrupt) raise(SIGINT);
    return result;
}
