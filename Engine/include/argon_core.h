#ifndef ARGON_CORE_H
#define ARGON_CORE_H
#include <stdint.h>
#include <stddef.h>

uint32_t argon_core_abi(void);
int32_t argon_screen_layout(size_t width, size_t height, double aspect, double x, double y, double *out, size_t count);
int32_t argon_audio_analyze(const int16_t *samples, size_t count, double *wave, size_t wave_capacity,
                            double *markers, size_t marker_capacity, size_t *wave_len, size_t *marker_len, double *bpm);
int32_t argon_offsets(const double *seconds, size_t count, double *positions);
int32_t argon_snap(const double *durations, const double *limits, size_t count, const double *beats, size_t beat_count, double tolerance, double *out);
int32_t argon_measure(const uint8_t *pixels,size_t len,size_t width,size_t height,double *out,size_t capacity);
int32_t argon_palette_rgba(uint8_t *pixels,size_t len,const uint8_t *palette,double strength);
int32_t argon_paint(size_t width, size_t height, double phase, uint32_t style, const uint8_t *colors, const double *samples, size_t count, uint8_t *pixels, size_t len);
int32_t argon_foley(uint32_t preset, uint32_t seed, int16_t *samples, size_t count);
int32_t argon_rapid_changes(const uint8_t *rgb, size_t len, size_t cells, size_t fps, uint8_t *out, size_t count);
int32_t argon_swatch_coverage(const uint8_t *rgb, size_t len, const uint8_t *swatches, size_t count, double *coverage);
#endif
