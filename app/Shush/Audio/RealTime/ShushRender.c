// ============================================================================================
// REAL-TIME AUDIO CODE.
//
// shush_render_ioproc runs on Core Audio's real-time IO thread. Everything it calls must finish
// in bounded time, so in this function and anything it reaches:
//   - no allocation or freeing,
//   - no locks, no waiting, no system calls,
//   - no Objective-C or Swift (no retain/release, no Swift concurrency),
//   - no logging.
// Gain and peak cross threads as 32-bit atomics holding a float's bits. The only state the IO thread
// owns alone is `current` (the gain ramp position).
// ============================================================================================

#include "ShushRender.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

struct ShushRenderContext {
  uint32_t targetGainBits;  // atomic: written by main, read by IO
  uint32_t peakBits;        // atomic: written by IO, read by main
  float current;            // IO thread only
  uint32_t tapBufferIndex;  // fixed before start
};

static inline uint32_t float_bits(float v) {
  uint32_t b;
  memcpy(&b, &v, sizeof b);
  return b;
}

static inline float bits_float(uint32_t b) {
  float v;
  memcpy(&v, &b, sizeof v);
  return v;
}

ShushRenderContext *shush_render_create(uint32_t tapBufferIndex) {
  ShushRenderContext *c = calloc(1, sizeof(ShushRenderContext));
  if (c == NULL) abort();
  c->targetGainBits = float_bits(1.0f);
  c->current = 1.0f;
  c->tapBufferIndex = tapBufferIndex;
  return c;
}

void shush_render_destroy(ShushRenderContext *context) { free(context); }

void shush_render_set_gain(ShushRenderContext *context, float gain) {
  if (!(gain >= 0.0f)) gain = 0.0f;  // also catches NaN
  if (gain > 1.0f) gain = 1.0f;
  __atomic_store_n(&context->targetGainBits, float_bits(gain), __ATOMIC_RELAXED);
}

float shush_render_gain(const ShushRenderContext *context) {
  return bits_float(__atomic_load_n(&context->targetGainBits, __ATOMIC_RELAXED));
}

float shush_render_peak(const ShushRenderContext *context) {
  return bits_float(__atomic_load_n(&context->peakBits, __ATOMIC_RELAXED));
}

// Output channel `k` counted across all output buffers (interleaved or not).
static inline float *out_channel(AudioBufferList *out, uint32_t k, uint32_t *stride) {
  for (uint32_t b = 0; b < out->mNumberBuffers; b++) {
    uint32_t n = out->mBuffers[b].mNumberChannels;
    if (k < n) {
      *stride = n;
      return out->mBuffers[b].mData == NULL ? NULL : ((float *)out->mBuffers[b].mData) + k;
    }
    k -= n;
  }
  return NULL;
}

OSStatus shush_render_ioproc(AudioObjectID inDevice, const AudioTimeStamp *inNow, const AudioBufferList *inInputData,
                             const AudioTimeStamp *inInputTime, AudioBufferList *outOutputData,
                             const AudioTimeStamp *inOutputTime, void *inClientData) {
  (void)inDevice;
  (void)inNow;
  (void)inInputTime;
  (void)inOutputTime;
  ShushRenderContext *c = (ShushRenderContext *)inClientData;

  // Silence first: whatever isn't written below stays quiet.
  uint32_t outChannels = 0;
  uint32_t outFrames = UINT32_MAX;
  for (uint32_t b = 0; b < outOutputData->mNumberBuffers; b++) {
    AudioBuffer *buf = &outOutputData->mBuffers[b];
    if (buf->mData != NULL) memset(buf->mData, 0, buf->mDataByteSize);
    if (buf->mNumberChannels > 0) {
      uint32_t frames = buf->mDataByteSize / (uint32_t)(sizeof(float) * buf->mNumberChannels);
      if (frames < outFrames) outFrames = frames;
    }
    outChannels += buf->mNumberChannels;
  }
  if (c == NULL || inInputData->mNumberBuffers == 0 || outChannels == 0 || outFrames == UINT32_MAX) return noErr;

  // The tap's stream comes after the output device's own input streams, if it has any.
  uint32_t ti = c->tapBufferIndex < inInputData->mNumberBuffers ? c->tapBufferIndex : inInputData->mNumberBuffers - 1;
  const AudioBuffer *in = &inInputData->mBuffers[ti];
  if (in->mData == NULL || in->mNumberChannels == 0) return noErr;
  uint32_t inChannels = in->mNumberChannels;
  uint32_t frames = in->mDataByteSize / (uint32_t)(sizeof(float) * inChannels);
  if (frames > outFrames) frames = outFrames;
  if (frames == 0) return noErr;
  const float *src = (const float *)in->mData;

  uint32_t strideL = 1, strideR = 1;
  float *left = out_channel(outOutputData, 0, &strideL);
  float *right = outChannels > 1 ? out_channel(outOutputData, 1, &strideR) : NULL;

  float target = bits_float(__atomic_load_n(&c->targetGainBits, __ATOMIC_RELAXED));
  float gain = c->current;
  float step = (target - gain) / (float)frames;
  float peak = 0.0f;

  for (uint32_t f = 0; f < frames; f++) {
    gain += step;
    float l = src[f * inChannels];
    float r = inChannels > 1 ? src[f * inChannels + 1] : l;
    l *= gain;
    r *= gain;
    if (right != NULL) {
      if (left != NULL) left[f * strideL] = l;
      right[f * strideR] = r;
    } else if (left != NULL) {
      left[f * strideL] = 0.5f * (l + r);
    }
    float m = fmaxf(fabsf(l), fabsf(r));
    if (m > peak) peak = m;
  }
  c->current = target;
  if (peak > 1.0f) peak = 1.0f;
  __atomic_store_n(&c->peakBits, float_bits(peak), __ATOMIC_RELAXED);
  return noErr;
}
