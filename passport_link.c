#include "passport_link.h"
#include <string.h>

void sk_parser_reset(sk_parser_t *parser) {
    if (!parser)
        return;
    parser->have = 0;
    parser->need = 0;
}

static uint8_t frame_xor(uint8_t type, uint16_t len, const uint8_t *payload) {
    uint8_t x = (uint8_t)(type ^ (len & 0xff) ^ (len >> 8));
    for (uint16_t i = 0; i < len; i++)
        x ^= payload[i];
    return x;
}

bool sk_parser_feed(sk_parser_t *parser, uint8_t byte, sk_frame_t *out) {
    if (!parser || !out)
        return false;
    if (parser->have == 0) {
        if (byte == SK_MAGIC0) {
            parser->buf[0] = byte;
            parser->have = 1;
        }
        return false;
    }
    if (parser->have == 1) {
        if (byte == SK_MAGIC1) {
            parser->buf[1] = byte;
            parser->have = 2;
        } else if (byte == SK_MAGIC0) {
            parser->buf[0] = byte;
            parser->have = 1;
        } else {
            parser->have = 0;
        }
        return false;
    }
    if (parser->have >= sizeof(parser->buf)) {
        sk_parser_reset(parser);
        return false;
    }
    parser->buf[parser->have++] = byte;
    if (parser->have == 5) {
        uint16_t len = (uint16_t)parser->buf[3] | ((uint16_t)parser->buf[4] << 8);
        if (len > SK_MAX_PAYLOAD) {
            sk_parser_reset(parser);
            return false;
        }
        parser->need = (uint16_t)(6 + len);
    }
    if (!parser->need || parser->have < parser->need)
        return false;
    uint8_t type = parser->buf[2];
    uint16_t len = (uint16_t)parser->buf[3] | ((uint16_t)parser->buf[4] << 8);
    uint8_t expect = frame_xor(type, len, parser->buf + 5);
    bool ok = parser->buf[5 + len] == expect;
    if (ok) {
        out->type = type;
        out->len = len;
        if (len)
            memcpy(out->payload, parser->buf + 5, len);
    }
    sk_parser_reset(parser);
    return ok;
}

int sk_map_button(uint8_t key, uint8_t event) {
    // BSP events: 0 PRESS, 1 CLICK, 2 DOUBLE, 3 LONG, 4 RELEASE.
    if (key == 0 && (event == 1 || event == 3))
        return SK_ACT_DELETE;
    if (key == 1 && event == 1)
        return SK_ACT_ENTER;
    if (key == 2 && event == 0)
        return SK_ACT_VOICE_DOWN;
    if (key == 2 && event == 4)
        return SK_ACT_VOICE_UP;
    return SK_ACT_NONE;
}
