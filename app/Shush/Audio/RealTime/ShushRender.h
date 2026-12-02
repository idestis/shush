// REAL-TIME AUDIO CODE. See ShushRender.c.
// Swift sees this header through Shush-Bridging-Header.h.

#ifndef SHUSH_RENDER_H
#define SHUSH_RENDER_H

#include <CoreAudio/CoreAudio.h>
#include <stdint.h>

/// State shared between the main thread and one IOProc. Opaque to Swift.
typedef struct ShushRenderContext ShushRenderContext;

/// Allocates a context with unity gain. Main thread only, before the IOProc starts.
ShushRenderContext *_Nonnull shush_render_create(uint32_t tapBufferIndex);

/// Frees a context. Main thread only, after AudioDeviceStop and AudioDeviceDestroyIOProcID returned.
void shush_render_destroy(ShushRenderContext *_Nonnull context);

/// Target gain, 0…1. Any thread; the IOProc ramps to it over one buffer.
void shush_render_set_gain(ShushRenderContext *_Nonnull context, float gain);
float shush_render_gain(const ShushRenderContext *_Nonnull context);

/// Peak of the last rendered buffer, after gain, 0…1. Any thread.
float shush_render_peak(const ShushRenderContext *_Nonnull context);

/// The IOProc. Pass the context as client data to AudioDeviceCreateIOProcID.
OSStatus shush_render_ioproc(AudioObjectID inDevice, const AudioTimeStamp *_Nonnull inNow,
                             const AudioBufferList *_Nonnull inInputData, const AudioTimeStamp *_Nonnull inInputTime,
                             AudioBufferList *_Nonnull outOutputData, const AudioTimeStamp *_Nonnull inOutputTime,
                             void *_Nullable inClientData);

#endif
