#pragma once
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>
typedef struct {
    double x, y, w, h;
} PadRect;
PadRect pad_rect(int32_t, uint8_t);
int32_t pad_hit(double, double, uint8_t);
int32_t pad_code(int32_t);
size_t pad_inserted(const uint16_t *, size_t, const uint16_t *, size_t, size_t, size_t);
uint32_t pad_samples(uint32_t, bool, bool);
bool pad_tracks(int32_t, double, double, uint8_t);
