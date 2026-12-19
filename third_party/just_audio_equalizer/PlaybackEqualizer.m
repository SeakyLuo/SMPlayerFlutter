#import "PlaybackEqualizer.h"
#import <MediaToolbox/MediaToolbox.h>
#import <stdatomic.h>
#import <math.h>

enum { bands = 10, wetIndex = 11, decayIndex = 12, parameters = 13 };
enum { combs = 4, lines = 7 };
typedef struct {
    float *samples;
    int length, cursor;
    float feedback, low;
} DelayLine;
typedef struct { DelayLine line[lines]; } Room;

static void clearRoom(Room *room) {
    for (int i = 0; i < lines; i++) {
        DelayLine *d = &room->line[i];
        memset(d->samples, 0, d->length * sizeof(float));
        d->low = 0;
    }
}

// Parallel damped combs followed by all-pass diffusion.
static inline float reverberate(Room *room, float x, float wet) {
    float y = 0;
    for (int i = 0; i < lines; i++) {
        DelayLine *d = &room->line[i];
        float tap = d->samples[d->cursor];
        if (i < combs) {
            d->low += .75f * (tap - d->low);
            d->samples[d->cursor] = x + d->feedback * d->low;
            y += tap * .25f;
        } else {
            float input = y + .5f * tap;
            d->samples[d->cursor] = input;
            y = tap - .5f * input;
        }
        if (++d->cursor == d->length) d->cursor = 0;
    }
    return x * (1 - .35f * wet) + y * wet;
}
static const double frequencies[bands] = {32,64,125,250,500,1000,2000,4000,8000,16000};

typedef struct { double b0,b1,b2,a1,a2; } Filter;
typedef struct { double z1,z2; } FilterMemory;
typedef struct {
    atomic_int gain[parameters];
    int applied[parameters];
    Room *rooms;
    float wet;
    Filter filters[bands];
    FilterMemory *history;
    AudioStreamBasicDescription format;
    double volume;
} Equalizer;

static void startTap(MTAudioProcessingTapRef tap, void *client, void **storage) {
    *storage = client;
}
static void releaseBuffers(Equalizer *eq) {
    if (eq->rooms) {
        for (int c = 0; c < eq->format.mChannelsPerFrame; c++)
            for (int i = 0; i < lines; i++) free(eq->rooms[c].line[i].samples);
        free(eq->rooms);
        eq->rooms = NULL;
    }
    free(eq->history);
    eq->history = NULL;
}
static void finishTap(MTAudioProcessingTapRef tap) {
    Equalizer *eq = MTAudioProcessingTapGetStorage(tap);
    releaseBuffers(eq);
    free(eq);
}
static void prepare(MTAudioProcessingTapRef tap, CMItemCount frames,
                    const AudioStreamBasicDescription *format) {
    Equalizer *eq = MTAudioProcessingTapGetStorage(tap);
    eq->format = *format;
    eq->history = calloc(format->mChannelsPerFrame * bands, sizeof(FilterMemory));
    static const int lengths[lines] = {1117, 1277, 1423, 1559, 557, 349, 223};
    eq->rooms = calloc(format->mChannelsPerFrame, sizeof(Room));
    for (int c = 0; c < format->mChannelsPerFrame; c++) {
        for (int i = 0; i < lines; i++) {
            DelayLine *d = &eq->rooms[c].line[i];
            d->length = (int)lround((lengths[i] + 23 * (c % 2)) * format->mSampleRate / 44100);
            d->samples = calloc(d->length, sizeof(float));
        }
    }
    for (int i = 0; i < parameters; ++i) eq->applied[i] = INT_MIN;
}
static void unprepare(MTAudioProcessingTapRef tap) {
    Equalizer *eq = MTAudioProcessingTapGetStorage(tap);
    releaseBuffers(eq);
}

// Peaking biquads, Q = sqrt(2) for octave spacing. Only the render thread
// touches coefficients and delay lines. UI updates publish integer dB values.
static void update(Equalizer *eq) {
    int decay = atomic_load(&eq->gain[decayIndex]);
    int amount = atomic_load(&eq->gain[wetIndex]);
    if (amount == 0 && eq->wet > 0)
        for (int c = 0; c < eq->format.mChannelsPerFrame; c++) clearRoom(&eq->rooms[c]);
    eq->wet = amount / 100.f;
    if (eq->applied[decayIndex] != decay) {
        eq->applied[decayIndex] = decay;
        for (int c = 0; c < eq->format.mChannelsPerFrame; c++) {
            for (int i = 0; i < combs; i++) {
                DelayLine *d = &eq->rooms[c].line[i];
                // Drop 60 dB over the selected decay time.
                d->feedback = pow(.001, 1000.0 * d->length / (eq->format.mSampleRate * decay));
            }
        }
    }
    for (int i = 0; i <= bands; ++i) {
        int db = atomic_load(&eq->gain[i]);
        if (eq->applied[i] == db) continue;
        eq->applied[i] = db;
        if (!i) {
            eq->volume = pow(10, db / 20.0);
            continue;
        }
        double f = frequencies[i-1];
        double w = 2 * M_PI * f / eq->format.mSampleRate;
        if (w >= M_PI || !db) {
            eq->filters[i-1] = (Filter){1,0,0,0,0};
            for (int c = 0; c < eq->format.mChannelsPerFrame; ++c)
                eq->history[c*bands+i-1] = (FilterMemory){0};
            continue;
        }
        double a = pow(10, db / 40.0);
        double alpha = sin(w) / (2 * M_SQRT2);
        double scale = 1 / (1 + alpha/a);
        double b1 = -2*cos(w)*scale;
        eq->filters[i-1] = (Filter){
            (1+alpha*a)*scale,b1,(1-alpha*a)*scale,b1,(1-alpha/a)*scale
        };
    }
}

static inline double processSample(Equalizer *eq, FilterMemory *delay, Room *room, double sample) {
    double x = sample * eq->volume;
    for (int i = 0; i < bands; ++i) {
        Filter f = eq->filters[i];
        double y = x*f.b0 + delay[i].z1;
        delay[i].z1 = x*f.b1 - y*f.a1 + delay[i].z2;
        delay[i].z2 = x*f.b2 - y*f.a2;
        x = y;
    }
    if (eq->wet > 0) x = reverberate(room, x, eq->wet);
    return fmax(-1, fmin(x, 1));
}

static void process(MTAudioProcessingTapRef tap, CMItemCount requested,
                    MTAudioProcessingTapFlags flags, AudioBufferList *list,
                    CMItemCount *frames, MTAudioProcessingTapFlags *outFlags) {
    OSStatus status = MTAudioProcessingTapGetSourceAudio(tap, requested, list, outFlags, NULL, frames);
    if (status != noErr) { *frames = 0; return; }
    Equalizer *eq = MTAudioProcessingTapGetStorage(tap);
    if (*outFlags & kMTAudioProcessingTapFlag_StartOfStream) {
        for (int c = 0; c < eq->format.mChannelsPerFrame; c++) clearRoom(&eq->rooms[c]);
        memset(eq->history, 0, sizeof(FilterMemory)*bands*eq->format.mChannelsPerFrame);
    }
    update(eq);
    int channel = 0;
    for (int b = 0; b < list->mNumberBuffers; ++b) {
        AudioBuffer buf = list->mBuffers[b];
        for (int c = 0; c < buf.mNumberChannels; ++c, ++channel) {
            FilterMemory *delay = eq->history + channel * bands;
            for (int i = c; i < *frames * buf.mNumberChannels; i += buf.mNumberChannels) {
                if (eq->format.mFormatFlags & kAudioFormatFlagIsFloat) {
                    float *data = buf.mData;
                    data[i] = processSample(eq, delay, &eq->rooms[channel], data[i]);
                } else if (eq->format.mBitsPerChannel == 16) {
                    int16_t *data = buf.mData;
                    data[i] = lrint(processSample(eq, delay, &eq->rooms[channel], data[i]/32768.0)*32767);
                } else if (eq->format.mBitsPerChannel == 32) {
                    int32_t *data = buf.mData;
                    data[i] = (int32_t)lrint(processSample(eq, delay, &eq->rooms[channel], data[i]/2147483648.0)*2147483647);
                }
            }
        }
    }
}

BOOL SMApplyEqualizer(AVPlayerItem *item, NSArray<NSNumber *> *gains) {
    if (!gains) {
        item.audioMix = nil;
        return YES;
    }
    MTAudioProcessingTapRef tap = item.audioMix.inputParameters.firstObject.audioTapProcessor;
    if (tap) {
        Equalizer *eq = MTAudioProcessingTapGetStorage(tap);
        for (int i = 0; i < parameters; ++i) atomic_store(&eq->gain[i], gains[i].intValue);
        return YES;
    }
    AVAssetTrack *track = nil;
    for (AVPlayerItemTrack *candidate in item.tracks) {
        if (candidate.enabled && [candidate.assetTrack.mediaType isEqual:AVMediaTypeAudio]) {
            track = candidate.assetTrack;
            break;
        }
    }
    if (!track) return NO;
    Equalizer *eq = calloc(1, sizeof(Equalizer));
    for (int i = 0; i < parameters; ++i) atomic_init(&eq->gain[i], gains[i].intValue);
    MTAudioProcessingTapCallbacks callbacks = {
        kMTAudioProcessingTapCallbacksVersion_0, eq, startTap, finishTap, prepare, unprepare, process
    };
    if (MTAudioProcessingTapCreate(NULL, &callbacks, kMTAudioProcessingTapCreationFlag_PostEffects, &tap)) {
        free(eq);
        return NO;
    }
    AVMutableAudioMixInputParameters *input = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
    input.audioTapProcessor = tap;
    CFRelease(tap);
    AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
    mix.inputParameters = @[input];
    item.audioMix = mix;
    return YES;
}
