/*
 * charger.c — a C stand-in for a two-connector car charger.
 *
 * There is no hardware in this sample. This program plays the charger: it
 * keeps an energy meter per connector (Wh, never reset) and reports both
 * meters and each connector's state every 0.4 s. "start A" / "stop A" on
 * stdin start and stop charging on a connector; while charging a connector
 * adds 250 Wh per report. The car on connector B is unplugged by its driver
 * five reports after it starts — the charger reports that on its own. The
 * numbers are fixed so a check can say what the screen must show.
 *
 *   out: {"A":{"wh":1200,"state":"idle"},"B":{"wh":5000,"state":"charging"}}
 *
 * Build: cc -O2 -o charger charger.c
 */
#include <stdio.h>
#include <string.h>
#include <sys/select.h>

int main(void) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    /* Unbuffered: a second command already sent must stay visible to select(). */
    setvbuf(stdin, NULL, _IONBF, 0);
    long wh[2] = { 1200, 5000 };
    int charging[2] = { 0, 0 };
    int ticks_b = -1;
    const char *state[2] = { "idle", "idle" };
    char line[64];
    for (;;) {
        fd_set fds;
        FD_ZERO(&fds);
        FD_SET(0, &fds);
        struct timeval tv = { 0, 400000 };
        if (select(1, &fds, NULL, NULL, &tv) > 0) {
            if (!fgets(line, sizeof line, stdin)) return 0;
            int c = strstr(line, " A") ? 0 : (strstr(line, " B") ? 1 : -1);
            if (c < 0) continue;
            if (strncmp(line, "start", 5) == 0) { charging[c] = 1; state[c] = "charging"; if (c == 1) ticks_b = 0; }
            else if (strncmp(line, "stop", 4) == 0) { charging[c] = 0; state[c] = "idle"; }
            continue;
        }
        for (int c = 0; c < 2; c++) if (charging[c]) wh[c] += 250;
        if (charging[1] && ++ticks_b >= 5) { charging[1] = 0; state[1] = "unplugged"; }
        printf("{\"A\":{\"wh\":%ld,\"state\":\"%s\"},\"B\":{\"wh\":%ld,\"state\":\"%s\"}}\n",
               wh[0], state[0], wh[1], state[1]);
    }
}
