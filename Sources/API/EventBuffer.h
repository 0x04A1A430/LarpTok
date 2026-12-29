#pragma once
#import "Events.h"

enum { LTKeyLimit = 512, LTTraceLimit = 64, LTTraceRate = 8 };

typedef struct {
    NSInteger count;
    NSUInteger last;
    BOOL traced, missing, api, startup;
} LTEventSlot;

typedef struct {
    NSUInteger index, second;
} LTTraceEntry;

typedef struct {
    LTEventSlot slots[LTKeyLimit];
    LTTraceEntry trace[LTTraceLimit];
    NSUInteger next, length, second, rate, dropped;
} LTEventBuffer;

// The caller serializes access. Known keys need only a lookup and integer updates.
// Only changes to the API allowlist should wake an opted-in uploader.
static inline BOOL LTAccumulate(LTEventBuffer *buffer, NSMutableDictionary<NSString *, NSNumber *> *indexes,
                                NSString *key, NSInteger delta, NSUInteger second) {
    if (!key.length || key.length > 96) return NO;
    NSNumber *number = indexes[key];
    NSUInteger index = number ? number.unsignedIntegerValue : indexes.count;
    if (index >= LTKeyLimit) {
        if (buffer->dropped < NSIntegerMax) buffer->dropped++;
        return NO;
    }
    LTEventSlot *slot = &buffer->slots[index];
    if (!number) {
        indexes[key] = @(index);
        slot->api = LTEventKind(key) != nil;
        slot->startup = [key hasPrefix:@"startup."];
    }
    if (!delta) return NO;
    if (delta < 0) {
        slot->missing = YES;
        slot->count = -1;
        return slot->api;
    }
    NSInteger previous = MAX(0, slot->count);
    slot->count = previous + MIN(delta, NSIntegerMax - previous);
    if (slot->traced && slot->last == second) return slot->api;
    if (buffer->second != second) {
        buffer->second = second;
        buffer->rate = 0;
    }
    // Preserve each startup milestone even during an initial burst of hooks.
    if (!slot->startup || slot->traced) {
        if (buffer->rate >= LTTraceRate) return slot->api;
        buffer->rate++;
    }
    slot->traced = YES;
    slot->last = second;
    buffer->trace[buffer->next] = (LTTraceEntry){index, second};
    buffer->next = (buffer->next + 1) % LTTraceLimit;
    if (buffer->length < LTTraceLimit) buffer->length++;
    return slot->api;
}

static inline NSDictionary *LTBufferSnapshot(const LTEventBuffer *buffer,
                                             NSDictionary<NSString *, NSNumber *> *indexes, BOOL apiOnly) {
    NSMutableDictionary *counts = [NSMutableDictionary dictionary];
    NSMutableDictionary *labels = [NSMutableDictionary dictionary];
    NSMutableArray *missing = [NSMutableArray array];
    for (NSString *key in indexes) {
        NSNumber *index = indexes[key];
        const LTEventSlot *slot = &buffer->slots[index.unsignedIntegerValue];
        if (apiOnly) {
            if (slot->api && slot->count) counts[key] = @(slot->count);
            continue;
        }
        BOOL error = [key hasSuffix:@"Error"] || [key hasSuffix:@"Failed"] || [key hasSuffix:@"Unavailable"];
        NSString *kind = error ? @"error" : (LTEventKind(key) ?: @"call");
        NSString *name = [NSString stringWithFormat:@"[%@] %@", kind, key];
        labels[index] = name;
        counts[name] = @(slot->count);
        if (slot->missing) [missing addObject:name];
    }
    if (apiOnly) return counts;
    NSMutableArray *recent = [NSMutableArray arrayWithCapacity:buffer->length];
    NSUInteger first = buffer->next + LTTraceLimit - buffer->length;
    for (NSUInteger i = 0; i < buffer->length; i++) {
        LTTraceEntry entry = buffer->trace[(first + i) % LTTraceLimit];
        [recent addObject:[NSString stringWithFormat:@"+%lus %@", (unsigned long)entry.second, labels[@(entry.index)]]];
    }
    [missing sortUsingSelector:@selector(compare:)];
    return @{@"counts": counts, @"missing": missing, @"recent": recent, @"droppedEvents": @(buffer->dropped)};
}
