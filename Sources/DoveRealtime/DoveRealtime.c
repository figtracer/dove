#include "DoveRealtime.h"

#include <stdatomic.h>
#include <stdlib.h>

struct DoveAudioState {
    atomic_int selected;
    atomic_int audibleSelected;
    atomic_int pendingSelected;
    atomic_int switchMode;
    atomic_bool playing;
    atomic_ullong frame;
    _Atomic(float) gainA;
    _Atomic(float) gainB;
};

DoveAudioState *DoveAudioStateCreate(void) {
    DoveAudioState *state = (DoveAudioState *)calloc(1, sizeof(DoveAudioState));
    if (state == NULL) {
        return NULL;
    }

    atomic_init(&state->selected, 0);
    atomic_init(&state->audibleSelected, 0);
    atomic_init(&state->pendingSelected, -1);
    atomic_init(&state->switchMode, 0);
    atomic_init(&state->playing, false);
    atomic_init(&state->frame, 0);
    atomic_init(&state->gainA, 1.0f);
    atomic_init(&state->gainB, 1.0f);

    return state;
}

void DoveAudioStateDestroy(DoveAudioState *state) {
    free(state);
}

void DoveAudioStateSetSelected(DoveAudioState *state, int32_t selected) {
    atomic_store_explicit(&state->selected, selected, memory_order_release);
    atomic_store_explicit(&state->audibleSelected, selected, memory_order_release);
    atomic_store_explicit(&state->pendingSelected, -1, memory_order_release);
}

int32_t DoveAudioStateGetSelected(const DoveAudioState *state) {
    return atomic_load_explicit(&state->selected, memory_order_acquire);
}

void DoveAudioStateSetAudibleSelected(DoveAudioState *state, int32_t selected) {
    atomic_store_explicit(&state->audibleSelected, selected, memory_order_release);
}

int32_t DoveAudioStateGetAudibleSelected(const DoveAudioState *state) {
    return atomic_load_explicit(&state->audibleSelected, memory_order_acquire);
}

void DoveAudioStateRequestSelected(DoveAudioState *state, int32_t selected) {
    atomic_store_explicit(&state->selected, selected, memory_order_release);
    atomic_store_explicit(&state->pendingSelected, selected, memory_order_release);
}

int32_t DoveAudioStateConsumePendingSelected(DoveAudioState *state) {
    return atomic_exchange_explicit(&state->pendingSelected, -1, memory_order_acq_rel);
}

void DoveAudioStateSetPlaying(DoveAudioState *state, bool playing) {
    atomic_store_explicit(&state->playing, playing, memory_order_release);
}

bool DoveAudioStateGetPlaying(const DoveAudioState *state) {
    return atomic_load_explicit(&state->playing, memory_order_acquire);
}

void DoveAudioStateSetFrame(DoveAudioState *state, uint64_t frame) {
    atomic_store_explicit(&state->frame, frame, memory_order_release);
}

uint64_t DoveAudioStateGetFrame(const DoveAudioState *state) {
    return atomic_load_explicit(&state->frame, memory_order_acquire);
}

uint64_t DoveAudioStateFetchAddFrame(DoveAudioState *state, uint32_t frames) {
    return atomic_fetch_add_explicit(&state->frame, frames, memory_order_acq_rel);
}

void DoveAudioStateSetGain(DoveAudioState *state, int32_t slot, float gain) {
    if (slot == 0) {
        atomic_store_explicit(&state->gainA, gain, memory_order_release);
    } else {
        atomic_store_explicit(&state->gainB, gain, memory_order_release);
    }
}

float DoveAudioStateGetGain(const DoveAudioState *state, int32_t slot) {
    if (slot == 0) {
        return atomic_load_explicit(&state->gainA, memory_order_acquire);
    }
    return atomic_load_explicit(&state->gainB, memory_order_acquire);
}

void DoveAudioStateSetSwitchMode(DoveAudioState *state, int32_t mode) {
    atomic_store_explicit(&state->switchMode, mode, memory_order_release);
}

int32_t DoveAudioStateGetSwitchMode(const DoveAudioState *state) {
    return atomic_load_explicit(&state->switchMode, memory_order_acquire);
}
