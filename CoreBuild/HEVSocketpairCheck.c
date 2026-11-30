/* HEV external descriptor smoke test. No system utun or private API. */
#include <arpa/inet.h>
#include <errno.h>
#include <poll.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>
#include "hev-main.h"

static const char config[] =
    "tunnel:\n"
    "  mtu: 1400\n"
    "  ipv4: 198.18.0.1\n"
    "  ipv6: 'fd00::1'\n"
    "  icmp: 'reply'\n"
    "socks5:\n"
    "  address: 127.0.0.1\n"
    "  port: 1080\n"
    "  udp: 'udp'\n"
    "misc:\n"
    "  log-file: null\n"
    "  log-level: error\n"
    "  task-stack-size: 24576\n"
    "  tcp-buffer-size: 4096\n"
    "  max-session-count: 64\n";

struct worker { int fd; int result; };
static void *run(void *arg) {
    struct worker *w = arg;
    w->result = hev_socks5_tunnel_main_from_str((const unsigned char *)config, (unsigned int)strlen(config), w->fd);
    return NULL;
}
static uint16_t checksum(const uint8_t *p, size_t n) {
    uint32_t sum = 0;
    while (n >= 2) { sum += ((uint32_t)p[0] << 8) | p[1]; p += 2; n -= 2; }
    if (n) sum += (uint32_t)*p << 8;
    while (sum >> 16) sum = (sum & 0xffff) + (sum >> 16);
    return (uint16_t)~sum;
}
static void put16(uint8_t *p, uint16_t v) { p[0] = v >> 8; p[1] = v & 255; }
static int cycle(void) {
    int fd[2];
    if (socketpair(AF_UNIX, SOCK_DGRAM, 0, fd)) { perror("socketpair"); return 1; }
    struct worker w = {fd[1], -1};
    pthread_t thread;
    if (pthread_create(&thread, NULL, run, &w)) { close(fd[0]); close(fd[1]); return 1; }
    // Darwin HEV framing: 4-byte big-endian address family, then IP datagram.
    uint8_t request[4 + 28] = {0};
    uint32_t family = htonl(AF_INET);
    memcpy(request, &family, 4);
    uint8_t *ip = request + 4;
    ip[0] = 0x45; put16(ip + 2, 28); ip[8] = 64; ip[9] = 1;
    inet_pton(AF_INET, "198.18.0.1", ip + 12);
    inet_pton(AF_INET, "203.0.113.1", ip + 16);
    put16(ip + 10, checksum(ip, 20));
    uint8_t *icmp = ip + 20;
    icmp[0] = 8; put16(icmp + 4, 123); put16(icmp + 6, 1);
    put16(icmp + 2, checksum(icmp, 8));
    int passed = 0;
    for (int attempt = 0; attempt < 8 && !passed; ++attempt) {
        if (send(fd[0], request, sizeof(request), MSG_DONTWAIT) < 0 && errno != EAGAIN) break;
        struct pollfd readfd = {.fd = fd[0], .events = POLLIN};
        if (poll(&readfd, 1, 500) <= 0) continue;
        uint8_t response[2048];
        ssize_t size = recv(fd[0], response, sizeof(response), 0);
        if (size < 32 || memcmp(response, &family, 4) != 0) continue;
        uint8_t *reply = response + 4;
        size_t header = (reply[0] & 15) * 4;
        if ((reply[0] >> 4) != 4 || header < 20 || size < (ssize_t)(4 + header + 8)) continue;
        passed = reply[9] == 1 && reply[header] == 0 &&
            memcmp(reply + 12, ip + 16, 4) == 0 && memcmp(reply + 16, ip + 12, 4) == 0 &&
            reply[header + 4] == 0 && reply[header + 5] == 123 &&
            reply[header + 6] == 0 && reply[header + 7] == 1;
    }
    hev_socks5_tunnel_quit();
    pthread_join(thread, NULL);
    close(fd[0]); close(fd[1]);
    if (!passed || w.result != 0) { fprintf(stderr, "HEV socketpair echo failed: echo=%d rc=%d\n", passed, w.result); return 1; }
    puts("HEV external descriptor IPv4 echo and stop passed");
    return 0;
}
int main(void) {
    if (cycle()) return 1;
    if (cycle()) return 1;
    puts("HEV external descriptor repeated lifecycle passed");
    return 0;
}
