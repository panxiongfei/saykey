#import <Foundation/Foundation.h>
#include "passport_link.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

static void test_parser(void) {
    uint8_t payload[] = {2, 0};
    uint8_t frame[16] = {'S', 'K', SK_TYPE_BTN, 2, 0, 2, 0, 0};
    frame[7] = (uint8_t)(SK_TYPE_BTN ^ 2 ^ 0 ^ 2 ^ 0);
    sk_parser_t parser;
    sk_frame_t out;
    sk_parser_reset(&parser);
    BOOL got = NO;
    for (int i = 0; i < 8; i++)
        got = sk_parser_feed(&parser, frame[i], &out);
    assert(got && out.type == SK_TYPE_BTN && out.len == 2);
    assert(out.payload[0] == 2 && out.payload[1] == 0);
    (void)payload;
}

static void test_map(void) {
    assert(sk_map_button(0, 1) == SK_ACT_DELETE);
    assert(sk_map_button(1, 1) == SK_ACT_ENTER);
    assert(sk_map_button(1, 3) == SK_ACT_NONE);
    assert(sk_map_button(2, 0) == SK_ACT_VOICE_DOWN);
    assert(sk_map_button(2, 4) == SK_ACT_VOICE_UP);
    assert(sk_map_button(2, 1) == SK_ACT_NONE);
}

int main(void) {
    @autoreleasepool {
        test_parser();
        test_map();
        NSLog(@"PASS passport link");
    }
    return 0;
}
