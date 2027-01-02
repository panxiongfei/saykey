#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#define SK_MAGIC0 0x53
#define SK_MAGIC1 0x4B
#define SK_MAX_PAYLOAD 640

enum {
    SK_TYPE_HELLO = 0x01,
    SK_TYPE_BTN = 0x02,
    SK_TYPE_PCM = 0x03,
    SK_TYPE_ACK = 0x04,
};

enum {
    SK_ACT_NONE = 0,
    SK_ACT_DELETE = 1,
    SK_ACT_ENTER = 2,
    SK_ACT_VOICE_DOWN = 3,
    SK_ACT_VOICE_UP = 4,
};

typedef struct {
    uint8_t buf[6 + SK_MAX_PAYLOAD];
    uint16_t have;
    uint16_t need;
} sk_parser_t;

typedef struct {
    uint8_t type;
    uint16_t len;
    uint8_t payload[SK_MAX_PAYLOAD];
} sk_frame_t;

void sk_parser_reset(sk_parser_t *parser);
// Feed one byte. Returns true when a complete valid frame is in *out.
bool sk_parser_feed(sk_parser_t *parser, uint8_t byte, sk_frame_t *out);
// Map Passport button events onto SayKey actions.
int sk_map_button(uint8_t key, uint8_t event);
