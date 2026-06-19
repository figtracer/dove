#ifndef DoveRealtime_h
#define DoveRealtime_h

#include <stdbool.h>
#include <stdint.h>

typedef struct DoveAudioState DoveAudioState;

DoveAudioState *DoveAudioStateCreate(void);
void DoveAudioStateDestroy(DoveAudioState *state);

void DoveAudioStateSetSelected(DoveAudioState *state, int32_t selected);
int32_t DoveAudioStateGetSelected(const DoveAudioState *state);
void DoveAudioStateSetAudibleSelected(DoveAudioState *state, int32_t selected);
int32_t DoveAudioStateGetAudibleSelected(const DoveAudioState *state);
void DoveAudioStateRequestSelected(DoveAudioState *state, int32_t selected);
int32_t DoveAudioStateConsumePendingSelected(DoveAudioState *state);

void DoveAudioStateSetPlaying(DoveAudioState *state, bool playing);
bool DoveAudioStateGetPlaying(const DoveAudioState *state);

void DoveAudioStateSetFrame(DoveAudioState *state, uint64_t frame);
uint64_t DoveAudioStateGetFrame(const DoveAudioState *state);
uint64_t DoveAudioStateFetchAddFrame(DoveAudioState *state, uint32_t frames);

void DoveAudioStateSetGain(DoveAudioState *state, int32_t slot, float gain);
float DoveAudioStateGetGain(const DoveAudioState *state, int32_t slot);

void DoveAudioStateSetSwitchMode(DoveAudioState *state, int32_t mode);
int32_t DoveAudioStateGetSwitchMode(const DoveAudioState *state);

#endif
